import 'dart:async';

import 'package:bhet/core/network/dio_client.dart';
import 'package:bhet/core/network/session_events.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/storage/token_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/test_app.dart';

void main() {
  late FakeApi api;
  late ProviderContainer container;
  late Dio dio;
  late TokenStorage storage;
  late int expiredEvents;

  setUp(() async {
    api = FakeApi();
    container = testContainer(api);
    dio = container.read(dioProvider);
    storage = container.read(tokenStorageProvider);
    await storage.saveTokens(
      accessToken: 'old-access',
      refreshToken: 'refresh-1',
    );
    expiredEvents = 0;
    final sub = container
        .read(sessionEventsProvider)
        .expired
        .listen((_) => expiredEvents++);
    addTearDown(sub.cancel);
  });

  /// GET /me answers 200 for the current token, 401 for anything else.
  void meAcceptsOnly(String token) {
    api.on('GET', '/me', (request) {
      return request.headers['Authorization'] == 'Bearer $token'
          ? FakeResponse.data({'ok': true})
          : FakeResponse.error(
              401,
              'TOKEN_EXPIRED',
              'Your session has expired',
            );
    });
  }

  void refreshIssues(String access, String refresh) {
    api.on(
      'POST',
      '/auth/refresh',
      (_) =>
          FakeResponse.data({'accessToken': access, 'refreshToken': refresh}),
    );
  }

  test('attaches the access token, but not to public requests', () async {
    meAcceptsOnly('old-access');
    api.on('POST', '/auth/login', (_) => FakeResponse.data(sessionJson()));
    await dio.get<dynamic>('/me');
    await dio.post<dynamic>('/auth/login', options: publicRequest());
    expect(
      api.calls('GET', '/me').single.headers['Authorization'],
      'Bearer old-access',
    );
    expect(
      api
          .calls('POST', '/auth/login')
          .single
          .headers
          .containsKey('Authorization'),
      isFalse,
    );
  });

  test(
    'on 401 it refreshes once, stores the rotated tokens and retries',
    () async {
      meAcceptsOnly('new-access');
      refreshIssues('new-access', 'refresh-2');

      final response = await dio.get<dynamic>('/me');

      expect(response.statusCode, 200);
      expect(api.calls('POST', '/auth/refresh').single.data, {
        'refreshToken': 'refresh-1',
      });
      expect(await storage.readAccessToken(), 'new-access');
      expect(await storage.readRefreshToken(), 'refresh-2');
      expect(api.calls('GET', '/me'), hasLength(2));
      expect(expiredEvents, 0);
    },
  );

  test('parallel 401s share ONE refresh (the server treats a reused refresh token as theft)', () async {
    meAcceptsOnly('new-access');
    final release = Completer<void>();
    api.on('POST', '/auth/refresh', (_) async {
      await release.future; // hold the refresh until all requests have failed
      return FakeResponse.data({
        'accessToken': 'new-access',
        'refreshToken': 'refresh-2',
      });
    });

    final requests = [for (var i = 0; i < 5; i++) dio.get<dynamic>('/me')];
    await Future<void>.delayed(const Duration(milliseconds: 20));
    release.complete();
    final responses = await Future.wait(requests);

    expect(responses.map((r) => r.statusCode), everyElement(200));
    expect(api.calls('POST', '/auth/refresh'), hasLength(1));
  });

  test('a request that failed after someone else refreshed just retries with the new token', () async {
    refreshIssues('unused', 'unused');
    api.on('GET', '/me', (request) async {
      if (request.headers['Authorization'] == 'Bearer new-access') {
        return FakeResponse.data({'ok': true});
      }
      // While this request (sent with the old token) was in flight, another
      // request refreshed the session.
      await storage.saveTokens(
        accessToken: 'new-access',
        refreshToken: 'refresh-2',
      );
      return FakeResponse.error(401, 'TOKEN_EXPIRED', 'expired');
    });

    final response = await dio.get<dynamic>('/me');

    expect(response.statusCode, 200);
    expect(
      api.calls('GET', '/me').first.headers['Authorization'],
      'Bearer old-access',
    );
    expect(api.calls('POST', '/auth/refresh'), isEmpty); // no second refresh
  });

  test('a rejected refresh token ends the session and does not loop', () async {
    meAcceptsOnly('never');
    api.on(
      'POST',
      '/auth/refresh',
      (_) => FakeResponse.error(
        401,
        'REFRESH_TOKEN_REUSED',
        'Please log in again',
      ),
    );

    await expectLater(
      dio.get<dynamic>('/me'),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          401,
        ),
      ),
    );
    expect(expiredEvents, 1);
    expect(api.calls('GET', '/me'), hasLength(1));
    expect(api.calls('POST', '/auth/refresh'), hasLength(1));
  });

  test('an unreachable server keeps the user signed in', () async {
    meAcceptsOnly('never');
    api.offline('POST', '/auth/refresh');
    await expectLater(dio.get<dynamic>('/me'), throwsA(isA<DioException>()));
    expect(expiredEvents, 0);
    expect(await storage.readRefreshToken(), 'refresh-1');
  });

  test(
    'a fresh token that is still refused ends the session (account gone)',
    () async {
      meAcceptsOnly('never');
      refreshIssues('new-access', 'refresh-2');
      await expectLater(dio.get<dynamic>('/me'), throwsA(isA<DioException>()));
      expect(expiredEvents, 1);
      expect(
        api.calls('GET', '/me'),
        hasLength(2),
      ); // original + one retry, no loop
    },
  );

  test(
    'wrong-password 401s on public endpoints never trigger a refresh',
    () async {
      api.on(
        'POST',
        '/auth/login',
        (_) => FakeResponse.error(401, 'INVALID_CREDENTIALS', 'Wrong'),
      );
      await expectLater(
        dio.post<dynamic>('/auth/login', options: publicRequest()),
        throwsA(isA<DioException>()),
      );
      expect(api.calls('POST', '/auth/refresh'), isEmpty);
      expect(expiredEvents, 0);
    },
  );

  test('without a refresh token the session simply ends', () async {
    await container.read(keyValueStoreProvider).delete('auth.refresh_token');
    final fresh = testContainer(
      api,
      MemoryKeyValueStore({'auth.access_token': 'old-access'}),
    );
    var events = 0;
    final sub = fresh
        .read(sessionEventsProvider)
        .expired
        .listen((_) => events++);
    addTearDown(sub.cancel);
    meAcceptsOnly('never');
    await expectLater(
      fresh.read(dioProvider).get<dynamic>('/me'),
      throwsA(isA<DioException>()),
    );
    expect(events, 1);
    expect(api.calls('POST', '/auth/refresh'), isEmpty);
  });
}
