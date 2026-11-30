import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/network/api_exception.dart';
import 'package:bhet/core/network/session_events.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/storage/token_storage.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:bhet/features/auth/providers/auth_forms.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/test_app.dart';

void main() {
  group('AuthController', () {
    test(
      'restores a saved session (works offline) or starts signed out',
      () async {
        final saved = testContainer(
          FakeApi(),
          MemoryKeyValueStore(signedInValues()),
        );
        final state = await settledAuth(saved);
        expect(
          state,
          isA<AuthSignedIn>().having(
            (s) => s.user.email,
            'email',
            'asha@example.test',
          ),
        );

        final empty = testContainer(FakeApi());
        expect(await settledAuth(empty), isA<AuthSignedOut>());
      },
    );

    test('discards saved data it cannot read', () async {
      final store = MemoryKeyValueStore({
        ...signedInValues(),
        'auth.user': '{"id":"not-a-number"}',
      });
      final container = testContainer(FakeApi(), store);
      expect(await settledAuth(container), isA<AuthSignedOut>());
      expect(store.values.containsKey('auth.refresh_token'), isFalse);
    });

    test('login stores tokens and the account', () async {
      final api = FakeApi()
        ..on(
          'POST',
          '/auth/login',
          (_) => FakeResponse.data(sessionJson(profileComplete: true)),
        );
      final store = MemoryKeyValueStore();
      final container = testContainer(api, store);
      await settledAuth(container);

      await container
          .read(authControllerProvider.notifier)
          .login('asha@example.test', 'Sunrise2026');

      final state = container.read(authControllerProvider) as AuthSignedIn;
      expect(state.profileComplete, isTrue);
      expect(store.values['auth.access_token'], 'access-1');
      expect(store.values['auth.refresh_token'], 'refresh-1');
      expect(api.calls('POST', '/auth/login').single.data, {
        'email': 'asha@example.test',
        'password': 'Sunrise2026',
      });
    });

    test(
      'a failed login stays signed out and reports the server code',
      () async {
        final api = FakeApi()
          ..on(
            'POST',
            '/auth/login',
            (_) => FakeResponse.error(
              403,
              'EMAIL_NOT_VERIFIED',
              'Please verify your email',
            ),
          );
        final container = testContainer(api);
        await settledAuth(container);
        await expectLater(
          container.read(authControllerProvider.notifier).login('a@b.co', 'x'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.code,
              'code',
              'EMAIL_NOT_VERIFIED',
            ),
          ),
        );
        expect(container.read(authControllerProvider), isA<AuthSignedOut>());
      },
    );

    test(
      'logout revokes the refresh token and signs out even when offline',
      () async {
        final api = FakeApi()
          ..on('POST', '/auth/logout', (_) => const FakeResponse(204));
        final store = MemoryKeyValueStore(signedInValues());
        final container = testContainer(api, store);
        await settledAuth(container);
        await container.read(authControllerProvider.notifier).logout();
        expect(api.calls('POST', '/auth/logout').single.data, {
          'refreshToken': 'refresh-1',
        });
        expect(container.read(authControllerProvider), isA<AuthSignedOut>());
        expect(store.values.keys, isNot(contains('auth.refresh_token')));

        final offlineApi = FakeApi()..offline('POST', '/auth/logout');
        final offline = testContainer(
          offlineApi,
          MemoryKeyValueStore(signedInValues()),
        );
        await settledAuth(offline);
        await offline.read(authControllerProvider.notifier).logout();
        expect(offline.read(authControllerProvider), isA<AuthSignedOut>());
      },
    );

    test('an expired session signs out with a notice', () async {
      final store = MemoryKeyValueStore(signedInValues());
      final container = testContainer(FakeApi(), store);
      await settledAuth(container);
      container.read(sessionEventsProvider).notifyExpired();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(authControllerProvider),
        isA<AuthSignedOut>().having((s) => s.notice, 'notice', S.sessionEnded),
      );
      expect(
        await container.read(tokenStorageProvider).readRefreshToken(),
        isNull,
      );
    });
  });

  group('forms', () {
    test(
      'register returns the development code when the server sends one',
      () async {
        final api = FakeApi()
          ..on(
            'POST',
            '/auth/register',
            (_) => FakeResponse.data({
              'user': userJson(verified: false),
              'devOtp': '482913',
            }),
          );
        final container = testContainer(api);
        final sent = await container
            .read(registerFormProvider.notifier)
            .submit(
              email: ' asha@example.test ',
              password: 'Sunrise2026',
              dateOfBirth: '2000-05-17',
            );
        expect(sent?.devOtp, '482913');
        expect(api.calls('POST', '/auth/register').single.data, {
          'email': 'asha@example.test',
          'password': 'Sunrise2026',
          'dateOfBirth': '2000-05-17',
        });
      },
    );

    test('errors land in the form state with the server details', () async {
      final api = FakeApi()
        ..on(
          'POST',
          '/auth/register',
          (_) => FakeResponse.error(
            409,
            'EMAIL_TAKEN',
            'An account with this email already exists',
          ),
        );
      final container = testContainer(api);
      final form = container.read(registerFormProvider.notifier);
      final listener = container.listen(registerFormProvider, (_, _) {});
      addTearDown(listener.close);
      final result = await form.submit(
        email: 'a@b.co',
        password: 'Sunrise2026',
        dateOfBirth: '2000-05-17',
      );
      expect(result, isNull);
      expect(form.error?.code, 'EMAIL_TAKEN');
    });

    test(
      'change password keeps this device signed in with the new tokens',
      () async {
        final api = FakeApi()
          ..on(
            'POST',
            '/auth/change-password',
            (_) => FakeResponse.data({
              'accessToken': 'access-2',
              'refreshToken': 'refresh-2',
            }),
          );
        final store = MemoryKeyValueStore(signedInValues());
        final container = testContainer(api, store);
        await settledAuth(container);
        final listener = container.listen(
          changePasswordFormProvider,
          (_, _) {},
        );
        addTearDown(listener.close);
        final done = await container
            .read(changePasswordFormProvider.notifier)
            .submit(
              currentPassword: 'Sunrise2026',
              newPassword: 'Moonrise2027',
            );
        expect(done, isTrue);
        expect(store.values['auth.refresh_token'], 'refresh-2');
        expect(
          api
              .calls('POST', '/auth/change-password')
              .single
              .headers['Authorization'],
          'Bearer access-1',
        );
      },
    );
  });
}
