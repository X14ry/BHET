// Live test of the app's auth stack (repository, controller, token storage,
// dio interceptor) against a REAL running backend. Skipped by default.
//
// Run with a backend in development mode (so codes come back as devOtp):
//   cd backend && npm run dev
//   cd mobile && flutter test test/integration \
//     --dart-define=LIVE_API_TESTS=true \
//     --dart-define=API_BASE_URL=http://127.0.0.1:4000/api/v1
@TestOn('vm')
library;

import 'package:bhet/core/network/api_exception.dart';
import 'package:bhet/core/network/dio_client.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/storage/token_storage.dart';
import 'package:bhet/features/auth/data/repository/auth_repository.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _live = bool.fromEnvironment('LIVE_API_TESTS');

ProviderContainer _container() {
  final container = ProviderContainer(
    overrides: [keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore())],
    retry: (retryCount, error) => null,
  );
  addTearDown(container.dispose);
  return container;
}

Future<AuthState> _settled(ProviderContainer c) async {
  while (c.read(authControllerProvider) is AuthRestoring) {
    await Future<void>.delayed(Duration.zero);
  }
  return c.read(authControllerProvider);
}

void main() {
  group('auth against the live backend', skip: _live ? false : 'set --dart-define=LIVE_API_TESTS=true', () {
    const password = 'Sunrise2026';
    final email = 'live.${DateTime.now().millisecondsSinceEpoch}@example.test';

    test('register -> not verified -> verify -> log in -> expired token is refreshed -> logout', () async {
      final c = _container();
      final repo = c.read(authRepositoryProvider);
      final auth = c.read(authControllerProvider.notifier);
      final storage = c.read(tokenStorageProvider);
      expect(await _settled(c), isA<AuthSignedOut>());

      final sent = await repo.register(
        email: email,
        password: password,
        dateOfBirth: '2000-05-17',
      );
      expect(
        sent.devOtp,
        matches(RegExp(r'^\d{6}$')),
        reason: 'run the backend with NODE_ENV=development',
      );

      await expectLater(
        auth.login(email, password),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'EMAIL_NOT_VERIFIED',
          ),
        ),
      );
      await expectLater(
        repo.verifyEmail(email: email, code: '000000'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'INVALID_OTP'),
        ),
      );
      await repo.verifyEmail(email: email, code: sent.devOtp!);

      final session = await auth.login(email, password);
      expect(c.read(authControllerProvider), isA<AuthSignedIn>());
      expect(session.profileComplete, isFalse);

      // An expired/invalid access token is refreshed transparently...
      final dio = c.read(dioProvider);
      final refreshBefore = await storage.readRefreshToken();
      await storage.saveTokens(
        accessToken: 'invalid.access.token',
        refreshToken: refreshBefore!,
      );
      final me = await dio.get<dynamic>('/me');
      expect(me.statusCode, 200);
      expect(await storage.readRefreshToken(), isNot(refreshBefore)); // rotated

      // ...and five parallel requests share ONE refresh. Two refreshes with
      // the same token would trip the server's reuse detection and end the
      // session, so all five succeeding (and the session surviving) proves it.
      await storage.saveTokens(
        accessToken: 'invalid.access.token',
        refreshToken: (await storage.readRefreshToken())!,
      );
      final parallel = await Future.wait([
        for (var i = 0; i < 5; i++) dio.get<dynamic>('/me'),
      ]);
      expect(parallel.map((r) => r.statusCode), everyElement(200));
      expect((await dio.get<dynamic>('/me')).statusCode, 200);
      expect(c.read(authControllerProvider), isA<AuthSignedIn>());

      // Logout revokes the refresh token on the server.
      final finalRefresh = await storage.readRefreshToken();
      await auth.logout();
      expect(c.read(authControllerProvider), isA<AuthSignedOut>());
      await expectLater(
        c
            .read(plainDioProvider)
            .post<dynamic>(
              '/auth/refresh',
              data: {'refreshToken': finalRefresh},
            ),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            401,
          ),
        ),
      );
    });

    test('forgot -> reset -> log in with the new password; change password keeps this device', () async {
      final c = _container();
      final repo = c.read(authRepositoryProvider);
      final auth = c.read(authControllerProvider.notifier);
      await _settled(c);

      final code = await repo.forgotPassword(email);
      await repo.resetPassword(
        email: email,
        code: code.devOtp!,
        newPassword: 'Moonrise2027',
      );
      await expectLater(
        auth.login(email, password),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'INVALID_CREDENTIALS',
          ),
        ),
      );
      await auth.login(email, 'Moonrise2027');

      final pair = await repo.changePassword(
        currentPassword: 'Moonrise2027',
        newPassword: 'Starlight2028',
      );
      await auth.replaceTokens(pair);
      expect((await c.read(dioProvider).get<dynamic>('/me')).statusCode, 200);
    });

    test('an ended session (refresh token revoked elsewhere) returns the app to signed out', () async {
      final c = _container();
      final auth = c.read(authControllerProvider.notifier);
      final storage = c.read(tokenStorageProvider);
      await _settled(c);
      await auth.login(email, 'Starlight2028');

      // Revoke this refresh token behind the app's back, then expire the access token.
      final refresh = await storage.readRefreshToken();
      await c
          .read(plainDioProvider)
          .post<dynamic>('/auth/logout', data: {'refreshToken': refresh});
      await storage.saveTokens(
        accessToken: 'invalid.access.token',
        refreshToken: refresh!,
      );

      await expectLater(
        c.read(dioProvider).get<dynamic>('/me'),
        throwsA(isA<DioException>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        c.read(authControllerProvider),
        isA<AuthSignedOut>().having((s) => s.notice, 'notice', isNotNull),
      );
    });
  });
}
