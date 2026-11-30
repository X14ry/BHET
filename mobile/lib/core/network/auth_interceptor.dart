import 'package:dio/dio.dart';

import '../storage/token_storage.dart';
import 'session_events.dart';

/// Result of one refresh attempt.
class _RefreshResult {
  const _RefreshResult.refreshed(String this.accessToken) : rejected = false;
  const _RefreshResult.rejected() : accessToken = null, rejected = true;
  const _RefreshResult.unavailable() : accessToken = null, rejected = false;

  final String? accessToken;

  /// The server refused the refresh token: the session is over.
  final bool rejected;
}

/// Attaches the access token and recovers from expired ones:
///
/// 1. Adds `Authorization: Bearer <access token>` unless the request is
///    marked `extra: {AuthInterceptor.skipAuth: true}` (login, register...).
/// 2. On a 401 it refreshes the session ONCE and retries the request ONCE.
///    Requests failing at the same time share one refresh. The backend
///    rotates refresh tokens and treats a reused one as theft, so two
///    parallel refreshes would sign the user out everywhere.
/// 3. If the refresh token is rejected, [SessionEvents.notifyExpired] fires
///    and the app returns to the login screen. If the server is just
///    unreachable, the user stays signed in and sees a network error.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this._storage,
    required Dio plainClient,
    required SessionEvents sessionEvents,
  }) : _plain = plainClient,
       _events = sessionEvents;

  /// Request option: send without a token and never try to refresh.
  static const skipAuth = 'bhet.skipAuth';
  static const _retried = 'bhet.retried';

  final TokenStorage _storage;

  /// Same base URL, no interceptors: used for the refresh call and retries.
  final Dio _plain;
  final SessionEvents _events;
  Future<_RefreshResult>? _inFlight;

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[skipAuth] != true) {
      final token = await _storage.readAccessToken();
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final canRecover =
        err.response?.statusCode == 401 &&
        options.extra[skipAuth] != true &&
        options.extra[_retried] != true;
    if (!canRecover) {
      handler.next(err);
      return;
    }

    // Another request may have refreshed while this one was in flight.
    final sentWith = _bearerOf(options);
    final current = await _storage.readAccessToken();
    String? token;
    if (current != null && current != sentWith) {
      token = current;
    } else {
      final result = await _refreshOnce();
      if (result.accessToken == null) {
        if (result.rejected) _events.notifyExpired();
        handler.next(err);
        return;
      }
      token = result.accessToken;
    }

    try {
      final retry = options.copyWith(
        headers: {...options.headers, 'Authorization': 'Bearer $token'},
        extra: {...options.extra, _retried: true},
      );
      handler.resolve(await _plain.fetch<dynamic>(retry));
    } on DioException catch (retryError) {
      // A fresh token still refused means the account is gone.
      if (retryError.response?.statusCode == 401) _events.notifyExpired();
      handler.next(retryError);
    }
  }

  /// For connections outside dio (the chat socket): returns a usable access
  /// token after [rejected] was refused as expired, sharing any refresh that
  /// is already running. Null when there is none (the session has ended, in
  /// which case the app is told, or the server can't be reached).
  Future<String?> renewAccessToken(String? rejected) async {
    final current = await _storage.readAccessToken();
    if (current != null && current != rejected) return current;
    final result = await _refreshOnce();
    if (result.rejected) _events.notifyExpired();
    return result.accessToken;
  }

  Future<_RefreshResult> _refreshOnce() {
    return _inFlight ??= _refresh().whenComplete(() => _inFlight = null);
  }

  Future<_RefreshResult> _refresh() async {
    final refreshToken = await _storage.readRefreshToken();
    if (refreshToken == null) return const _RefreshResult.rejected();
    try {
      final response = await _plain.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      final data = response.data!['data'] as Map<String, dynamic>;
      final access = data['accessToken'] as String;
      await _storage.saveTokens(
        accessToken: access,
        refreshToken: data['refreshToken'] as String,
      );
      return _RefreshResult.refreshed(access);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        return const _RefreshResult.rejected();
      }
      return const _RefreshResult.unavailable();
    }
  }

  static String? _bearerOf(RequestOptions options) {
    final header = options.headers['Authorization'];
    if (header is String && header.startsWith('Bearer ')) {
      return header.substring(7);
    }
    return null;
  }
}
