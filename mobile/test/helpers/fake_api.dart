import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bhet/core/realtime/realtime_client.dart';
import 'package:bhet/features/activities/data/repository/esewa_launcher.dart';
import 'package:dio/dio.dart';

/// What a fake route answers.
class FakeResponse {
  const FakeResponse(this.status, [this.body, this.contentType]);

  final int status;
  final Object? body;

  /// JSON unless set; a String [body] with another type is sent as is.
  final String? contentType;

  /// A plain-text answer, like `GET /meetups/:id/share-text`.
  static FakeResponse text(String text) =>
      FakeResponse(200, text, 'text/plain; charset=utf-8');

  static FakeResponse data(Object? data, {int status = 200}) =>
      FakeResponse(status, {'data': data});

  static FakeResponse error(
    int status,
    String code,
    String message, {
    List<Map<String, String>>? details,
  }) {
    return FakeResponse(status, {
      'error': {'code': code, 'message': message, 'details': ?details},
    });
  }
}

typedef FakeHandler = FutureOr<FakeResponse> Function(RequestOptions request);

/// In-memory HTTP transport for dio: routes are "METHOD /path" (the path as
/// the app passes it, without the base URL). Records every request.
class FakeApi implements HttpClientAdapter {
  final Map<String, FakeHandler> _routes = {};

  /// The socket that goes with this server (set by `FakeBackend`).
  RealtimeClient? realtime;

  /// The eSewa page stand-in (see FakeBackend.esewa).
  EsewaLauncher? esewa;
  final List<RequestOptions> requests = [];

  void on(String method, String path, FakeHandler handler) =>
      _routes['$method $path'] = handler;

  /// Makes `method path` fail as if the network were down.
  void offline(String method, String path) => on(method, path, (request) {
    throw DioException(
      requestOptions: request,
      type: DioExceptionType.connectionError,
    );
  });

  List<RequestOptions> calls(String method, String path) =>
      requests.where((r) => r.method == method && r.path == path).toList();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final handler = _routes['${options.method} ${options.path}'];
    final response = handler == null
        ? FakeResponse.error(
            404,
            'NOT_FOUND',
            'No fake route for ${options.method} ${options.path}',
          )
        : await handler(options);
    final raw = response.contentType != null && response.body is String;
    return ResponseBody.fromString(
      response.body == null
          ? ''
          : raw
          ? response.body! as String
          : jsonEncode(response.body),
      response.status,
      headers: {
        Headers.contentTypeHeader: [
          response.contentType ?? Headers.jsonContentType,
        ],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Canned server payloads.
Map<String, dynamic> userJson({
  int id = 1,
  String email = 'asha@example.test',
  bool verified = true,
}) => {
  'id': id,
  'email': email,
  'role': 'USER',
  'status': 'ACTIVE',
  'emailVerified': verified,
  'dateOfBirth': '2000-05-17',
  'age': 26,
  'createdAt': '2026-11-26T12:00:00.000Z',
};

Map<String, dynamic> sessionJson({
  String access = 'access-1',
  String refresh = 'refresh-1',
  bool profileComplete = false,
}) => {
  'accessToken': access,
  'refreshToken': refresh,
  'user': userJson(),
  'profileComplete': profileComplete,
};
