// Live test of the Phase 7 data layer (profile, photos, preferences,
// discovery, interactions, connections) against a REAL running backend.
// Skipped by default. Run it like the auth live test:
//   cd backend && npm run dev     (NODE_ENV=development, demo seed optional)
//   cd mobile && flutter test test/integration \
//     --dart-define=LIVE_API_TESTS=true \
//     --dart-define=API_BASE_URL=http://127.0.0.1:4000/api/v1
@TestOn('vm')
library;

import 'dart:convert';

import 'package:bhet/core/models/intention.dart';
import 'package:bhet/core/network/api_exception.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/auth/data/repository/auth_repository.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:bhet/features/connections/data/repository/connections_repository.dart';
import 'package:bhet/features/discovery/data/models/discovery_models.dart';
import 'package:bhet/features/discovery/data/repository/discovery_repository.dart';
import 'package:bhet/features/preferences/data/models/preferences.dart';
import 'package:bhet/features/preferences/data/repository/preferences_repository.dart';
import 'package:bhet/features/profile/data/repository/catalog_repository.dart';
import 'package:bhet/features/profile/data/repository/profile_repository.dart';
import 'package:bhet/features/profile/providers/profile_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

const _live = bool.fromEnvironment('LIVE_API_TESTS');

/// A valid 1 x 1 PNG (the server decodes and re-encodes every upload).
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

/// One signed-in phone: its own container, storage and session.
class _Phone {
  _Phone(this.email)
    : container = ProviderContainer(
        overrides: [
          keyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        ],
        retry: (retryCount, error) => null,
      );

  final String email;
  final ProviderContainer container;

  T read<T>(ProviderListenable<T> provider) => container.read(provider);

  Future<int> signUp(String password) async {
    while (read(authControllerProvider) is AuthRestoring) {
      await Future<void>.delayed(Duration.zero);
    }
    final repo = read(authRepositoryProvider);
    final sent = await repo.register(
      email: email,
      password: password,
      dateOfBirth: '2000-05-17',
    );
    await repo.verifyEmail(email: email, code: sent.devOtp!);
    final session = await read(authControllerProvider.notifier)
        .login(email, password);
    expect(session.profileComplete, isFalse);
    return session.user.id;
  }
}

void main() {
  group(
    'profile -> discovery -> match against the live backend',
    skip: _live ? false : 'set --dart-define=LIVE_API_TESTS=true',
    () {
      const password = 'Sunrise2026';
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final asha = _Phone('live.asha.$stamp@example.test');
      final bina = _Phone('live.bina.$stamp@example.test');
      late int ashaId;
      late int binaId;
      late List<int> interestIds;
      late int areaId;
      tearDownAll(() {
        asha.container.dispose();
        bina.container.dispose();
      });

      test('both sign up; discovery needs a complete profile', () async {
        ashaId = await asha.signUp(password);
        binaId = await bina.signUp(password);
        await expectLater(
          asha.read(discoveryRepositoryProvider).fetch(),
          throwsA(isA<ApiException>()),
        );

        final catalog = asha.read(catalogRepositoryProvider);
        final interests = await catalog.interests();
        final areas = await catalog.areas();
        final genders = await catalog.genders();
        expect(interests.length, greaterThanOrEqualTo(3));
        expect(genders.map((g) => g.code), contains('WOMAN'));
        interestIds = [for (final i in interests.take(3)) i.id];
        areaId = areas.first.id;
      });

      test('setup steps, saved one by one, complete the profile', () async {
        for (final phone in [asha, bina]) {
          // The same calls the setup screens make, through MeController so
          // the session learns that the profile is complete.
          phone.container.listen(meControllerProvider, (_, _) {});
          var me = await phone.read(meControllerProvider.future);
          expect(me.missing, [
            'displayName',
            'gender',
            'intention',
            'interests',
            'area',
          ]);
          final saver = phone.read(profileSaverProvider.notifier);
          phone.container.listen(profileSaverProvider, (_, _) {});
          final name = phone == asha ? 'Asha' : 'Bina';
          me = (await saver.saveBasics(
            displayName: name,
            gender: 'WOMAN',
            bio: '',
          ))!;
          expect(me.displayName, name);
          expect(me.bio, isNull);
          me = (await saver.saveIntention(Intention.friends))!;
          me = (await saver.saveInterests(interestIds))!;
          expect(me.interests.map((i) => i.id), unorderedEquals(interestIds));
          expect(me.missing, ['area']);
          me = (await saver.saveArea(areaId: areaId, showArea: true))!;
          expect(me.profileComplete, isTrue);
          final auth = phone.read(authControllerProvider) as AuthSignedIn;
          expect(auth.profileComplete, isTrue);
        }
      });

      test('photos: upload two, make the second main, delete one', () async {
        final repo = asha.read(profileRepositoryProvider);
        final first = await repo.uploadPhoto(
          PickedPhoto(bytes: _png, filename: 'one.png'),
        );
        final second = await repo.uploadPhoto(
          PickedPhoto(bytes: _png, filename: 'two.png'),
        );
        await repo.reorderPhotos([second.id, first.id]);
        var me = await repo.fetchMe();
        expect(me.photos.map((p) => p.id), [second.id, first.id]);
        expect(me.photos.first.url, startsWith('http'));

        await repo.deletePhoto(first.id);
        me = await repo.fetchMe();
        expect(me.photos.map((p) => p.id), [second.id]);
      });

      test('preferences save and come back as saved', () async {
        final repo = asha.read(preferencesRepositoryProvider);
        final defaults = await repo.fetch();
        expect(defaults.isDefault, isTrue);
        expect(defaults.intentionFilter, IntentionFilter.friends);
        final saved = await repo.save(
          defaults.copyWith(
            ageMin: 18,
            ageMax: 40,
            showGender: () => ['WOMAN'],
          ),
        );
        expect(saved.isDefault, isFalse);
        expect(saved.ageMax, 40);
        expect(saved.showGender, ['WOMAN']);
        expect(saved.maxDistanceKm, isNull);
      });

      test(
        'they find each other with a reason; a like back is a match',
        () async {
          Future<DiscoveryCard> find(_Phone phone, int userId) async {
            final repo = phone.read(discoveryRepositoryProvider);
            String? cursor;
            for (var page = 0; page < 20; page++) {
              final result = await repo.fetch(cursor: cursor, limit: 20);
              for (final card in result.cards) {
                if (card.userId == userId) return card;
              }
              cursor = result.nextCursor;
              if (cursor == null) break;
            }
            fail('user $userId was not in discovery');
          }

          final binaCard = await find(asha, binaId);
          expect(binaCard.displayName, 'Bina');
          expect(binaCard.intention, Intention.friends);
          expect(binaCard.whyShown, isNotEmpty);
          expect(
            binaCard.sharedInterests.map((i) => i.id),
            unorderedEquals(interestIds),
          );
          expect(binaCard.areaLabel, isNotNull);
          expect(binaCard.distanceBand, isNotNull);

          final first = await asha
              .read(discoveryRepositoryProvider)
              .interact(binaId, InteractionType.like);
          expect(first.matched, isFalse);

          await find(bina, ashaId);
          final back = await bina
              .read(discoveryRepositoryProvider)
              .interact(ashaId, InteractionType.like);
          expect(back.matched, isTrue);
          final connection = back.connection!;
          expect(connection.otherUser.userId, ashaId);
          expect(connection.otherUser.displayName, 'Asha');
          expect(connection.otherUser.photos, hasLength(1));
          expect(connection.sharedInterests, hasLength(3));
          expect(connection.icebreakers, isNotEmpty);

          // Both see the connection; nothing has been said yet.
          final list = await asha.read(connectionsRepositoryProvider).list();
          final row = list.singleWhere((c) => c.otherUser.userId == binaId);
          expect(row.id, connection.id);
          expect(row.lastMessage, isNull);
          expect(row.unreadCount, 0);
          final detail = await asha
              .read(connectionsRepositoryProvider)
              .detail(connection.id);
          expect(detail.otherUser.displayName, 'Bina');

          // Matched people leave discovery.
          final again = await asha
              .read(discoveryRepositoryProvider)
              .fetch(limit: 20);
          expect(again.cards.map((c) => c.userId), isNot(contains(binaId)));
        },
      );
    },
  );
}
