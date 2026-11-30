import 'dart:async';

import 'package:flutter/foundation.dart';

import '../l10n/app_strings.dart';
import '../network/api_exception.dart';

enum RealtimeStatus { disconnected, connecting, connected }

/// One server -> app event (`chat:message`, `connection:removed`, ...).
@immutable
class RealtimeEvent {
  const RealtimeEvent(this.name, this.data);

  final String name;
  final Map<String, dynamic> data;
}

/// The app's live connection to the server (Socket.IO in the app, a fake in
/// tests). Screens never use it directly; chat and the lists listen through
/// providers.
abstract interface class RealtimeClient {
  RealtimeStatus get status;
  Stream<RealtimeStatus> get statusChanges;
  Stream<RealtimeEvent> get events;

  /// Starts connecting (and keeps reconnecting with backoff).
  void connect();

  /// Sends a client event and waits for the server's acknowledgement.
  /// Returns the ack without `ok`; throws [ApiException] when the server
  /// answers `ok: false`, the socket is not connected, or it takes too long.
  Future<Map<String, dynamic>> request(
    String event,
    Map<String, dynamic> payload, {
    Duration timeout,
  });

  Future<void> dispose();
}

/// Turns an acknowledgement into its result, or the error it carries.
Map<String, dynamic> parseAck(Object? ack) {
  if (ack is! Map) {
    throw const ApiException(
      kind: ApiErrorKind.unknown,
      code: 'BAD_ACK',
      message: S.unknownError,
    );
  }
  final map = Map<String, dynamic>.from(ack);
  if (map['ok'] == true) return map..remove('ok');
  final error = map['error'] is Map
      ? Map<String, dynamic>.from(map['error'] as Map)
      : const <String, dynamic>{};
  final code = error['code'] is String ? error['code'] as String : 'UNKNOWN';
  final message = error['message'];
  throw ApiException(
    kind: code == 'INTERNAL_ERROR' ? ApiErrorKind.server : ApiErrorKind.client,
    code: code,
    message: code == 'INTERNAL_ERROR'
        ? S.serverError
        : (message is String && message.isNotEmpty ? message : S.unknownError),
    details: [
      if (error['details'] is List)
        for (final d in error['details'] as List)
          if (d is Map)
            FieldError('${d['path'] ?? ''}', '${d['message'] ?? ''}'),
    ],
  );
}

const realtimeOffline = ApiException(
  kind: ApiErrorKind.network,
  code: 'SOCKET_DISCONNECTED',
  message: S.networkError,
);

const realtimeTimeout = ApiException(
  kind: ApiErrorKind.timeout,
  code: 'SOCKET_TIMEOUT',
  message: S.timeoutError,
);

/// Used while signed out: never connects, every request fails as offline.
class DisconnectedRealtimeClient implements RealtimeClient {
  final _status = StreamController<RealtimeStatus>.broadcast();
  final _events = StreamController<RealtimeEvent>.broadcast();

  @override
  RealtimeStatus get status => RealtimeStatus.disconnected;
  @override
  Stream<RealtimeStatus> get statusChanges => _status.stream;
  @override
  Stream<RealtimeEvent> get events => _events.stream;
  @override
  void connect() {}
  @override
  Future<Map<String, dynamic>> request(
    String event,
    Map<String, dynamic> payload, {
    Duration timeout = const Duration(seconds: 10),
  }) async => throw realtimeOffline;
  @override
  Future<void> dispose() async {
    await _status.close();
    await _events.close();
  }
}
