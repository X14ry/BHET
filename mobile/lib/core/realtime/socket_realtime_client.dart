import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import 'realtime_client.dart';

/// Reads the access token for each connection attempt.
typedef TokenReader = Future<String?> Function();

/// Returns a fresh access token after [rejected] was refused as expired
/// (null: none available, so stop trying).
typedef TokenRenewer = Future<String?> Function(String? rejected);

/// Socket.IO connection (docs/API.md -> Realtime).
///
/// * Every connection attempt sends the token stored at that moment, so a
///   token refreshed by a REST call is picked up automatically.
/// * Network drops reconnect on their own with exponential backoff
///   (1 s doubling to 30 s, with jitter).
/// * A refused handshake is final for that socket. With `TOKEN_EXPIRED` the
///   token is renewed through the shared auth interceptor and the socket
///   connects again; other refusals (suspended, signed out) stop.
class SocketRealtimeClient implements RealtimeClient {
  SocketRealtimeClient({
    required String serverOrigin,
    required this._readToken,
    required this._renewToken,
  }) {
    _socket = io.io(
      serverOrigin,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableForceNew()
          .enableReconnection()
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(30000)
          .setRandomizationFactor(0.5)
          .setAuthFn((send) async {
            _lastToken = await _readToken();
            send({'token': _lastToken});
          })
          .build(),
    );
    _socket
      ..onConnect((_) => _setStatus(RealtimeStatus.connected))
      ..onDisconnect((_) => _setStatus(RealtimeStatus.connecting))
      ..onReconnectAttempt((_) => _setStatus(RealtimeStatus.connecting))
      ..onConnectError(_onConnectError)
      ..onAny((event, [data]) {
        if (_disposed || data is! Map) return;
        _events.add(RealtimeEvent(event, Map<String, dynamic>.from(data)));
      });
  }

  final TokenReader _readToken;
  final TokenRenewer _renewToken;
  late final io.Socket _socket;
  final _statusController = StreamController<RealtimeStatus>.broadcast();
  final _events = StreamController<RealtimeEvent>.broadcast();
  RealtimeStatus _status = RealtimeStatus.disconnected;
  String? _lastToken;
  int _renewals = 0;
  bool _disposed = false;

  @override
  RealtimeStatus get status => _status;
  @override
  Stream<RealtimeStatus> get statusChanges => _statusController.stream;
  @override
  Stream<RealtimeEvent> get events => _events.stream;

  void _setStatus(RealtimeStatus status) {
    if (_disposed || status == _status) return;
    if (status == RealtimeStatus.connected) _renewals = 0;
    _status = status;
    _statusController.add(status);
  }

  @override
  void connect() {
    if (_disposed) return;
    _setStatus(RealtimeStatus.connecting);
    _socket.connect();
  }

  Future<void> _onConnectError(dynamic error) async {
    // Transport errors (no network) arrive as plain values and the manager
    // retries them itself. A refused handshake carries `data.code`.
    final code = error is Map && error['data'] is Map
        ? (error['data'] as Map)['code']
        : null;
    if (code == null || _disposed) return;
    if ((code == 'TOKEN_EXPIRED' || code == 'INVALID_TOKEN') && _renewals < 3) {
      _renewals++;
      final token = await _renewToken(_lastToken);
      if (token != null && !_disposed) {
        _socket.connect();
        return;
      }
    }
    _setStatus(RealtimeStatus.disconnected);
  }

  @override
  Future<Map<String, dynamic>> request(
    String event,
    Map<String, dynamic> payload, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (_disposed || !_socket.connected) throw realtimeOffline;
    final completer = Completer<Object?>();
    _socket.emitWithAck(
      event,
      payload,
      ack: (Object? ack) {
        if (!completer.isCompleted) completer.complete(ack);
      },
    );
    final ack = await completer.future.timeout(
      timeout,
      onTimeout: () => throw realtimeTimeout,
    );
    return parseAck(ack);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _socket
      ..clearListeners()
      ..dispose();
    await _statusController.close();
    await _events.close();
  }
}
