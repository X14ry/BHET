// Live test of Phase 9 (trusted contacts, push device tokens, data export,
// account deletion) against a REAL running backend. Skipped by default.
// Run like the other live tests:
//   cd backend && npm run dev
//   cd mobile && flutter test test/integration \
//     --dart-define=LIVE_API_TESTS=true \
//     --dart-define=API_BASE_URL=http://127.0.0.1:4000/api/v1
@TestOn('vm')
library;

import 'dart:convert';

import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/models/intention.dart';
import 'package:bhet/core/network/api_exception.dart';
import 'package:bhet/core/realtime/realtime_client.dart';
import 'package:bhet/core/realtime/realtime_providers.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/auth/data/repository/auth_repository.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:bhet/features/chat/data/repository/chat_repository.dart';
import 'package:bhet/features/connections/data/repository/connections_repository.dart';
import 'package:bhet/features/discovery/data/models/discovery_models.dart';
import 'package:bhet/features/discovery/data/repository/discovery_repository.dart';
import 'package:bhet/features/notifications/data/repository/device_token_repository.dart';
import 'package:bhet/features/profile/data/repository/catalog_repository.dart';
import 'package:bhet/features/profile/data/repository/profile_repository.dart';
import 'package:bhet/features/safety/data/repository/trusted_contacts_repository.dart';
import 'package:bhet/features/settings/data/repository/account_repository.dart';
import 'package:bhet/features/settings/providers/settings_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

const _live = bool.fromEnvironment('LIVE_API_TESTS');
const _password = 'Sunrise2026';

class _Phone {
  _Phone(this.name)
    : container = ProviderContainer(
        overrides: [
          keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        ],
        retry: (retryCount, error) => null,
      );

  final String name;
  final ProviderContainer container;
  late final String email =
      'live9.${name.toLowerCase()}.${DateTime.now().microsecondsSinceEpoch}@example.test';
  late int id;

  T read<T>(ProviderListenable<T> provider) => container.read(provider);

  Future<void> signUpWithProfile() async {
    while (read(authControllerProvider) is AuthRestoring) {
      await Future<void>.delayed(Duration.zero);
    }
    final auth = read(authRepositoryProvider);
    final sent = await auth.register(
      email: email,
      password: _password,
      dateOfBirth: '2000-05-17',
    );
    await auth.verifyEmail(email: email, code: sent.devOtp!);
    id = (await read(
      authControllerProvider.notifier,
    ).login(email, _password)).user.id;
    final catalog = read(catalogRepositoryProvider);
    final interests = await catalog.interests();
    final areas = await catalog.areas();
    final profile = read(profileRepositoryProvider);
    await profile.updateProfile(
      displayName: name,
      gender: 'WOMAN',
      intention: Intention.friends,
      areaId: areas.first.id,
    );
    final me = await profile.setInterests([
      for (final i in interests.take(3)) i.id,
    ]);
    expect(me.profileComplete, isTrue);
  }
}

Future<void> _until(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  final end = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(end)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

Future<ApiException> _apiError(Future<Object?> call) async {
  try {
    await call;
  } on ApiException catch (error) {
    return error;
  }
  fail('expected an ApiException');
}

void main() {
  group(
    'settings, trusted contacts, export and deletion against the live backend',
    skip: _live ? false : 'set --dart-define=LIVE_API_TESTS=true',
    () {
      final asha = _Phone('Asha');
      final bina = _Phone('Bina');
      late int connectionId;
      tearDownAll(() {
        asha.container.dispose();
        bina.container.dispose();
      });

      test('two users sign up, match and exchange a message', () async {
        await asha.signUpWithProfile();
        await bina.signUpWithProfile();
        await asha
            .read(discoveryRepositoryProvider)
            .interact(bina.id, InteractionType.like);
        final result = await bina
            .read(discoveryRepositoryProvider)
            .interact(asha.id, InteractionType.like);
        expect(result.matched, isTrue);
        connectionId = result.connection!.id;
        await asha
            .read(chatRepositoryProvider)
            .send(connectionId, 'Namaste Bina!', 'live9-1');
      });

      test('trusted contacts: normalised, at most 3, only your own', () async {
        final repo = asha.read(trustedContactsRepositoryProvider);
        final didi = await repo.add(
          name: '  Didi  ',
          phone: '+977 981-234 5678',
          email: '',
        );
        expect(didi.name, 'Didi');
        expect(didi.phone, '+9779812345678');
        expect(didi.email, isNull);
        await repo.add(name: 'Ram dai', email: 'Ram@Example.test');
        await repo.add(name: 'Anu', phone: '9801234567');
        final list = await repo.list();
        expect(list, hasLength(3));
        expect(list[1].email, 'ram@example.test');

        final full = await _apiError(
          repo.add(name: 'Fourth', phone: '9800000000'),
        );
        expect(full.code, 'TRUSTED_CONTACT_LIMIT');
        expect(full.statusCode, 409);

        final bad = await _apiError(
          bina
              .read(trustedContactsRepositoryProvider)
              .add(name: 'X', phone: '123'),
        );
        expect(bad.fieldError('phone'), isNotNull);

        // Someone else's contact can't be deleted.
        final notMine = await _apiError(
          bina.read(trustedContactsRepositoryProvider).remove(didi.id),
        );
        expect(notMine.code, 'TRUSTED_CONTACT_NOT_FOUND');

        await repo.remove(list.last.id);
        expect(await repo.list(), hasLength(2));
      });

      test('push device token: registered, then removed', () async {
        final tokens = asha.read(deviceTokenRepositoryProvider);
        await tokens.register('live9-token-${asha.id}');
        var export = await asha.read(accountRepositoryProvider).exportData();
        expect(export['devices'], hasLength(1));
        expect((export['devices'] as List).single['platform'], 'ANDROID');

        await tokens.unregister('live9-token-${asha.id}');
        export = await asha.read(accountRepositoryProvider).exportData();
        expect(export['devices'], isEmpty);
      });

      test('export: everything about me, nothing secret', () async {
        asha.container.listen(dataExporterProvider, (_, _) {});
        final file = await asha.read(dataExporterProvider.notifier).download();
        expect(file, isNotNull);
        final text = utf8.decode(file!.bytes);
        final json = jsonDecode(text) as Map<String, dynamic>;
        expect(json['format'], 'bhet-export-v1');
        expect((json['account'] as Map)['email'], asha.email);
        expect(json['trustedContacts'], hasLength(2));
        expect(json['connections'], hasLength(1));
        expect((json['messages'] as List).single['body'], 'Namaste Bina!');
        expect(file.counts['Messages'], 1);
        expect(text, isNot(contains('password')));
        expect(text, isNot(contains(_password)));
      });

      test('delete account: wrong password refused; then the session ends '
          'and the chat disappears for the other person live', () async {
        final binaSocket = bina.read(realtimeClientProvider);
        bina.container.listen(realtimeClientProvider, (_, _) {});
        await _until(() => binaSocket.status == RealtimeStatus.connected);
        final removed = binaSocket.events.firstWhere(
          (e) => e.name == 'connection:removed',
        );

        asha.container.listen(accountDeleterProvider, (_, _) {});
        final deleter = asha.read(accountDeleterProvider.notifier);
        expect(await deleter.delete('Wrong-pass-1'), isNull);
        expect(deleter.error?.code, 'WRONG_PASSWORD');
        expect(asha.read(authControllerProvider), isA<AuthSignedIn>());

        expect(await deleter.delete(_password), isTrue);
        final auth = asha.read(authControllerProvider);
        expect(auth, isA<AuthSignedOut>());
        expect((auth as AuthSignedOut).notice, S.accountDeleted);

        final event = await removed.timeout(const Duration(seconds: 5));
        expect(event.data['connectionId'], connectionId);
        final binaConnections = await bina
            .read(connectionsRepositoryProvider)
            .list();
        expect(binaConnections.where((c) => c.id == connectionId), isEmpty);

        // The account is gone: logging in fails, and the email is free again.
        final login = await _apiError(
          asha
              .read(authRepositoryProvider)
              .login(email: asha.email, password: _password),
        );
        expect(login.statusCode, 401);
        final again = await asha
            .read(authRepositoryProvider)
            .register(
              email: asha.email,
              password: _password,
              dateOfBirth: '2000-05-17',
            );
        expect(again.devOtp, isNotNull);
      });
    },
  );
}
