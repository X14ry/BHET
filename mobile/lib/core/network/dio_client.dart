import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../storage/token_storage.dart';
import 'auth_interceptor.dart';
import 'session_events.dart';

BaseOptions _baseOptions() => BaseOptions(
  baseUrl: AppConfig.apiBaseUrl,
  connectTimeout: AppConfig.connectTimeout,
  receiveTimeout: AppConfig.receiveTimeout,
  sendTimeout: AppConfig.sendTimeout,
  contentType: Headers.jsonContentType,
  responseType: ResponseType.json,
  headers: {'Accept': 'application/json'},
);

/// Tests replace the transport (no real network) by overriding this.
final httpClientAdapterProvider = Provider<HttpClientAdapter?>((ref) => null);

/// Client without interceptors: used by the auth interceptor itself.
final plainDioProvider = Provider<Dio>((ref) {
  final dio = Dio(_baseOptions());
  final adapter = ref.watch(httpClientAdapterProvider);
  if (adapter != null) dio.httpClientAdapter = adapter;
  ref.onDispose(dio.close);
  return dio;
});

/// One interceptor for the whole app, so REST calls and the chat socket
/// share a single refresh (two parallel refreshes would end the session).
final authInterceptorProvider = Provider<AuthInterceptor>(
  (ref) => AuthInterceptor(
    storage: ref.watch(tokenStorageProvider),
    plainClient: ref.watch(plainDioProvider),
    sessionEvents: ref.watch(sessionEventsProvider),
  ),
);

/// The client every repository uses: attaches tokens and refreshes them.
final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(_baseOptions());
  final adapter = ref.watch(httpClientAdapterProvider);
  if (adapter != null) dio.httpClientAdapter = adapter;
  dio.interceptors.add(ref.watch(authInterceptorProvider));
  ref.onDispose(dio.close);
  return dio;
});

/// Request options for public endpoints (no token, no refresh on 401).
Options publicRequest() => Options(extra: {AuthInterceptor.skipAuth: true});
