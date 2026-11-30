import 'dart:async';

import 'package:bhet/core/realtime/realtime_client.dart';

typedef FakeAckHandler = FutureOr<Map<String, dynamic>> Function(
  Map<String, dynamic> payload,
);

/// In-memory stand-in for the Socket.IO connection. Tests push server
/// events with [emit] and answer client events through [on].
class FakeRealtime implements RealtimeClient {
  FakeRealtime({RealtimeStatus status = RealtimeStatus.connected})
    : _current = status;

  RealtimeStatus _current;
  final _statusController = StreamController<RealtimeStatus>.broadcast();
  final _eventsController = StreamController<RealtimeEvent>.broadcast();
  final Map<String, FakeAckHandler> _handlers = {};

  /// Every client event sent, in order.
  final List<RealtimeEvent> sent = [];
  int connects = 0;

  void on(String event, FakeAckHandler handler) => _handlers[event] = handler;

  List<Map<String, dynamic>> sentOf(String event) => [
    for (final e in sent)
      if (e.name == event) e.data,
  ];

  /// A server -> app event.
  void emit(String name, Map<String, dynamic> data) =>
      _eventsController.add(RealtimeEvent(name, data));

  void setStatus(RealtimeStatus status) {
    _current = status;
    _statusController.add(status);
  }

  @override
  RealtimeStatus get status => _current;
  @override
  Stream<RealtimeStatus> get statusChanges => _statusController.stream;
  @override
  Stream<RealtimeEvent> get events => _eventsController.stream;

  @override
  void connect() => connects++;

  @override
  Future<Map<String, dynamic>> request(
    String event,
    Map<String, dynamic> payload, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (_current != RealtimeStatus.connected) throw realtimeOffline;
    sent.add(RealtimeEvent(event, payload));
    final handler = _handlers[event];
    final answer = handler == null
        ? <String, dynamic>{}
        : await handler(payload);
    // Same unwrapping as the real client: `ok: false` becomes an error.
    return parseAck(
      answer.containsKey('ok') ? answer : {'ok': true, ...answer},
    );
  }

  /// Kept usable: the app disposes its client at sign-out, and tests may
  /// sign in again with the same fake.
  @override
  Future<void> dispose() async {}
}
