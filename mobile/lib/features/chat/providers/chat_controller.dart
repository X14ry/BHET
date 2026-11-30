import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../../core/realtime/realtime_providers.dart';
import '../../auth/providers/auth_controller.dart';
import '../data/models/chat_models.dart';
import '../data/repository/chat_repository.dart';

enum PendingStatus { sending, failed }

/// A message typed here that the server has not confirmed yet.
@immutable
class PendingMessage {
  const PendingMessage({
    required this.clientId,
    required this.body,
    required this.createdAt,
    this.status = PendingStatus.sending,
    this.error,
  });

  final String clientId;
  final String body;
  final DateTime createdAt;
  final PendingStatus status;

  /// Why it failed, for the "Not sent" label.
  final String? error;

  PendingMessage withStatus(PendingStatus status, [String? error]) =>
      PendingMessage(
        clientId: clientId,
        body: body,
        createdAt: createdAt,
        status: status,
        error: error,
      );
}

@immutable
class ChatState {
  const ChatState({
    required this.myId,
    required this.messages,
    this.pending = const [],
    this.nextBefore,
    this.loadingOlder = false,
    this.otherTyping = false,
    this.endedReason,
  });

  final int myId;

  /// Confirmed messages, oldest first.
  final List<ChatMessage> messages;

  /// Not yet confirmed, in the order they were written (shown last).
  final List<PendingMessage> pending;
  final int? nextBefore;
  final bool loadingOlder;
  final bool otherTyping;

  /// Set when the chat ended while open (`connection:removed` reason).
  final String? endedReason;

  bool get hasOlder => nextBefore != null;
  bool get ended => endedReason != null;
  bool get isEmpty => messages.isEmpty && pending.isEmpty;

  /// My newest message the other person has read ("Seen").
  int? get seenMessageId {
    for (final m in messages.reversed) {
      if (m.senderId == myId && m.readAt != null) return m.id;
    }
    return null;
  }

  ChatState copyWith({
    List<ChatMessage>? messages,
    List<PendingMessage>? pending,
    int? Function()? nextBefore,
    bool? loadingOlder,
    bool? otherTyping,
    String? endedReason,
  }) => ChatState(
    myId: myId,
    messages: messages ?? this.messages,
    pending: pending ?? this.pending,
    nextBefore: nextBefore != null ? nextBefore() : this.nextBefore,
    loadingOlder: loadingOlder ?? this.loadingOlder,
    otherTyping: otherTyping ?? this.otherTyping,
    endedReason: endedReason ?? this.endedReason,
  );
}

/// One open chat. Lives while the chat screen is open.
///
/// * History comes from REST (newest page first, older pages on scroll).
/// * Sending is optimistic: the message shows at once as "Sending", goes over
///   the socket (or REST when the socket is down) with a client id, and is
///   replaced by the stored message. A failure keeps it as "Not sent" with
///   Retry; retrying reuses the client id, so the server never stores it
///   twice even if the first attempt actually arrived.
/// * After a reconnect it re-joins the room and loads the newest page, so
///   messages sent meanwhile appear.
class ChatController extends AsyncNotifier<ChatState> {
  ChatController(this.connectionId);

  final int connectionId;

  static const typingIdle = Duration(seconds: 3);
  static const typingShownFor = Duration(seconds: 6);
  static const _readDelay = Duration(milliseconds: 300);

  final _early = <RealtimeEvent>[];
  Timer? _typingStop;
  Timer? _otherTypingTimeout;
  Timer? _readTimer;
  bool _typingSent = false;
  int _lastReadSent = 0;

  ChatRepository get _repo => ref.read(chatRepositoryProvider);
  RealtimeClient get _client => ref.read(realtimeClientProvider);

  @override
  Future<ChatState> build() async {
    final myId = ref.watch(sessionUserIdProvider) ?? 0;
    final client = ref.watch(realtimeClientProvider);
    final events = client.events.listen(_onEvent);
    final status = client.statusChanges.listen((status) {
      if (status == RealtimeStatus.connected) {
        unawaited(_join());
        unawaited(_catchUp());
      }
    });
    ref.onDispose(() {
      events.cancel();
      status.cancel();
      _typingStop?.cancel();
      _otherTypingTimeout?.cancel();
      _readTimer?.cancel();
      if (client.status == RealtimeStatus.connected) {
        unawaited(
          client
              .request('chat:leave', {'connectionId': connectionId})
              .then<void>((_) {}, onError: (Object _) {}),
        );
      }
    });
    if (client.status == RealtimeStatus.connected) unawaited(_join());

    final page = await _repo.history(connectionId);
    var state = ChatState(
      myId: myId,
      messages: page.messages,
      nextBefore: page.nextBefore,
    );
    for (final event in _early) {
      state = _apply(state, event);
    }
    _early.clear();
    _scheduleRead(state);
    return state;
  }

  Future<void> _join() async {
    try {
      await _client.request('chat:join', {'connectionId': connectionId});
    } on ApiException {
      // Only typing indicators need the room; messages arrive regardless.
    }
  }

  /// Fills the gap after a reconnect.
  Future<void> _catchUp() async {
    final current = state.value;
    if (current == null) return;
    try {
      final page = await _repo.history(connectionId);
      final latest = state.value;
      if (latest == null || !ref.mounted) return;
      var next = latest;
      for (final m in page.messages) {
        next = _withMessage(next, m);
      }
      state = AsyncData(next);
      _scheduleRead(next);
    } on ApiException {
      // Still offline: the next reconnect tries again.
    }
  }

  void _onEvent(RealtimeEvent event) {
    if (event.data['connectionId'] != connectionId) return;
    final current = state.value;
    if (current == null) {
      _early.add(event);
      return;
    }
    final next = _apply(current, event);
    if (!identical(next, current)) state = AsyncData(next);
    if (event.name == 'chat:message') _scheduleRead(next);
  }

  ChatState _apply(ChatState s, RealtimeEvent event) {
    final data = event.data;
    switch (event.name) {
      case 'chat:message':
        final message = ChatMessage.fromJson(data);
        var next = _withMessage(s, message);
        if (message.senderId != s.myId) {
          next = next.copyWith(otherTyping: false);
        }
        return next;
      case 'chat:typing':
        if (data['userId'] == s.myId) return s;
        final typing = data['isTyping'] == true;
        _otherTypingTimeout?.cancel();
        if (typing) {
          // A lost "stopped typing" must not leave the indicator on forever.
          _otherTypingTimeout = Timer(typingShownFor, () {
            final now = state.value;
            if (ref.mounted && now != null && now.otherTyping) {
              state = AsyncData(now.copyWith(otherTyping: false));
            }
          });
        }
        return s.copyWith(otherTyping: typing);
      case 'chat:read':
        final receipt = ReadReceipt.fromJson(data);
        if (receipt.readerId == s.myId) return s;
        final upTo = receipt.upToMessageId ?? 1 << 62;
        return s.copyWith(
          messages: [
            for (final m in s.messages)
              m.senderId == s.myId && m.id <= upTo && m.readAt == null
                  ? m.markedRead(receipt.readAt)
                  : m,
          ],
        );
      case 'connection:removed':
        return s.copyWith(
          endedReason: '${data['reason'] ?? 'UNMATCHED'}',
          otherTyping: false,
        );
    }
    return s;
  }

  /// Adds (or keeps) [message] in id order and drops its pending copy.
  ChatState _withMessage(ChatState s, ChatMessage message) {
    final pending = [
      for (final p in s.pending)
        if (message.clientId == null || p.clientId != message.clientId) p,
    ];
    if (s.messages.any((m) => m.id == message.id)) {
      return pending.length == s.pending.length
          ? s
          : s.copyWith(pending: pending);
    }
    final messages = [...s.messages, message]
      ..sort((a, b) => a.id.compareTo(b.id));
    return s.copyWith(messages: messages, pending: pending);
  }

  static final _random = Random();

  static String newClientId() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final suffix = List.generate(
      12,
      (_) => chars[_random.nextInt(chars.length)],
    ).join();
    return 'm${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}$suffix';
  }

  /// Shows [text] at once and sends it.
  Future<void> send(String text) async {
    final body = text.trim();
    final current = state.value;
    if (body.isEmpty || current == null || current.ended) return;
    final pending = PendingMessage(
      clientId: newClientId(),
      body: body,
      createdAt: DateTime.now(),
    );
    state = AsyncData(current.copyWith(pending: [...current.pending, pending]));
    stopTyping();
    await _deliver(pending);
  }

  Future<void> retry(String clientId) async {
    final current = state.value;
    if (current == null) return;
    final match = current.pending.where((p) => p.clientId == clientId);
    if (match.isEmpty || match.first.status != PendingStatus.failed) return;
    final sending = match.first.withStatus(PendingStatus.sending);
    _replacePending(sending);
    await _deliver(sending);
  }

  /// Removes a message that could not be sent.
  void discard(String clientId) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        pending: [
          for (final p in current.pending)
            if (p.clientId != clientId) p,
        ],
      ),
    );
  }

  void _replacePending(PendingMessage updated) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        pending: [
          for (final p in current.pending)
            p.clientId == updated.clientId ? updated : p,
        ],
      ),
    );
  }

  Future<void> _deliver(PendingMessage pending) async {
    try {
      final message = await _sendOnce(pending);
      if (!ref.mounted) return;
      final current = state.value;
      if (current != null) state = AsyncData(_withMessage(current, message));
    } on ApiException catch (error) {
      if (!ref.mounted) return;
      _replacePending(pending.withStatus(PendingStatus.failed, error.message));
    }
  }

  Future<ChatMessage> _sendOnce(PendingMessage pending) async {
    final payload = {
      'connectionId': connectionId,
      'body': pending.body,
      'clientId': pending.clientId,
    };
    if (_client.status == RealtimeStatus.connected) {
      try {
        final ack = await _client.request('chat:send', payload);
        return ChatMessage.fromJson(ack['message'] as Map<String, dynamic>);
      } on ApiException catch (error) {
        // The server refused it: REST would refuse it too.
        if (!error.isConnectivity) rethrow;
        // The socket dropped or timed out (the message may even have
        // arrived): REST with the same client id is safe.
      }
    }
    return _repo.send(connectionId, pending.body, pending.clientId);
  }

  /// Call on every edit of the message field.
  void typing() {
    final current = state.value;
    if (current == null || current.ended) return;
    if (!_typingSent) {
      _typingSent = true;
      _sendTyping(true);
    }
    _typingStop?.cancel();
    _typingStop = Timer(typingIdle, stopTyping);
  }

  void stopTyping() {
    _typingStop?.cancel();
    if (!_typingSent) return;
    _typingSent = false;
    _sendTyping(false);
  }

  void _sendTyping(bool isTyping) {
    if (_client.status != RealtimeStatus.connected) return;
    unawaited(
      _client
          .request('chat:typing', {
            'connectionId': connectionId,
            'isTyping': isTyping,
          })
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }

  /// Marks the other person's messages read while this chat is open.
  void _scheduleRead(ChatState s) {
    int? newest;
    for (final m in s.messages.reversed) {
      if (m.senderId != s.myId) {
        newest = m.id;
        break;
      }
    }
    if (newest == null || newest <= _lastReadSent) return;
    final upTo = newest;
    _readTimer?.cancel();
    _readTimer = Timer(_readDelay, () => unawaited(_markRead(upTo)));
  }

  Future<void> _markRead(int upTo) async {
    if (!ref.mounted || upTo <= _lastReadSent) return;
    _lastReadSent = upTo;
    try {
      if (_client.status == RealtimeStatus.connected) {
        await _client.request('chat:read', {
          'connectionId': connectionId,
          'upToMessageId': upTo,
        });
      } else {
        await _repo.markRead(connectionId, upToMessageId: upTo);
      }
    } on ApiException {
      _lastReadSent = 0; // try again with the next message or reconnect
    }
  }

  Future<void> loadOlder() async {
    final current = state.value;
    if (current == null || !current.hasOlder || current.loadingOlder) return;
    state = AsyncData(current.copyWith(loadingOlder: true));
    try {
      final page = await _repo.history(
        connectionId,
        before: current.nextBefore,
      );
      final latest = state.value ?? current;
      final known = {for (final m in latest.messages) m.id};
      state = AsyncData(
        latest.copyWith(
          messages: [
            ...page.messages.where((m) => !known.contains(m.id)),
            ...latest.messages,
          ],
          nextBefore: () => page.nextBefore,
          loadingOlder: false,
        ),
      );
    } on ApiException {
      final latest = state.value;
      if (latest != null) {
        state = AsyncData(latest.copyWith(loadingOlder: false));
      }
    }
  }
}

final chatControllerProvider = AsyncNotifierProvider.autoDispose
    .family<ChatController, ChatState, int>(ChatController.new);

/// Shown when a chat ended while it was open.
String chatEndedMessage(String reason) => switch (reason) {
  'BLOCKED' => S.chatEndedBlocked,
  'UNAVAILABLE' => S.chatEndedUnavailable,
  _ => S.chatEnded,
};
