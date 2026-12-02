import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../l10n/app_strings.dart';

enum ApiErrorKind {
  /// No connection to the server (offline, wrong address, server down).
  network,

  /// The server did not answer in time.
  timeout,

  /// 401: not signed in or the session ended.
  unauthorized,

  /// Any other 4xx: the server refused the request (validation, conflict...).
  client,

  /// 5xx.
  server,

  /// The request was cancelled by the app.
  cancelled,

  unknown,
}

/// One invalid field reported by the server (`error.details`).
class FieldError {
  const FieldError(this.path, this.message);
  final String path;
  final String message;
}

/// Every network failure is converted into this, with a message that can be
/// shown to the user as-is. `code` is the server's `error.code` (for example
/// `EMAIL_NOT_VERIFIED`) or a local code such as `NETWORK_ERROR`.
class ApiException implements Exception {
  const ApiException({
    required this.kind,
    required this.code,
    required this.message,
    this.statusCode,
    this.details = const [],
  });

  final ApiErrorKind kind;
  final String code;
  final String message;
  final int? statusCode;
  final List<FieldError> details;

  bool get isConnectivity =>
      kind == ApiErrorKind.network || kind == ApiErrorKind.timeout;

  /// The server's message for one field, e.g. `fieldError('email')`.
  String? fieldError(String path) {
    for (final detail in details) {
      if (detail.path == path) return detail.message;
    }
    return null;
  }

  factory ApiException.fromDio(DioException error) {
    final inner = error.error;
    if (inner is ApiException) return inner;

    switch (error.type) {
      // The connection never opened: the server is unreachable (wrong
      // address, other network, server down), not slow.
      case DioExceptionType.connectionTimeout:
        final hint = AppConfig.unreachableHint();
        return ApiException(
          kind: ApiErrorKind.network,
          code: 'CONNECT_TIMEOUT',
          message: hint == null
              ? S.cantReachServer
              : '${S.cantReachServer}\n$hint',
        );
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const ApiException(
          kind: ApiErrorKind.timeout,
          code: 'TIMEOUT',
          message: S.timeoutError,
        );
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return const ApiException(
          kind: ApiErrorKind.network,
          code: 'NETWORK_ERROR',
          message: S.networkError,
        );
      case DioExceptionType.cancel:
        return const ApiException(
          kind: ApiErrorKind.cancelled,
          code: 'CANCELLED',
          message: S.unknownError,
        );
      case DioExceptionType.badResponse:
        return _fromResponse(error.response);
      case DioExceptionType.unknown:
        return const ApiException(
          kind: ApiErrorKind.unknown,
          code: 'UNKNOWN',
          message: S.unknownError,
        );
    }
  }

  static ApiException _fromResponse(Response<dynamic>? response) {
    final status = response?.statusCode ?? 0;
    final kind = switch (status) {
      401 => ApiErrorKind.unauthorized,
      >= 500 => ApiErrorKind.server,
      _ => ApiErrorKind.client,
    };
    final data = response?.data;
    final body = data is Map && data['error'] is Map
        ? data['error'] as Map
        : const {};
    final rawDetails = body['details'];
    final details = <FieldError>[
      if (rawDetails is List)
        for (final item in rawDetails)
          if (item is Map)
            FieldError('${item['path'] ?? ''}', '${item['message'] ?? ''}'),
    ];
    final serverMessage = body['message'];
    return ApiException(
      kind: kind,
      code: body['code'] is String ? body['code'] as String : 'HTTP_$status',
      // Server messages are written for users; 5xx details are never shown.
      message: kind == ApiErrorKind.server
          ? S.serverError
          : (serverMessage is String && serverMessage.isNotEmpty
                ? serverMessage
                : S.unknownError),
      statusCode: status,
      details: details,
    );
  }

  @override
  String toString() => 'ApiException($code, $statusCode): $message';
}

/// Runs a dio call and converts failures into [ApiException].
Future<T> apiCall<T>(Future<T> Function() request) async {
  try {
    return await request();
  } on DioException catch (error) {
    throw ApiException.fromDio(error);
  }
}
