import 'dart:async';

import 'package:bhet/core/models/intention.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/utils/media_url.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:bhet/features/connections/data/models/connection_models.dart';
import 'package:bhet/features/connections/presentation/screens/connections_screen.dart';
import 'package:bhet/features/discovery/data/models/discovery_models.dart';
import 'package:bhet/features/discovery/providers/discovery_providers.dart';
import 'package:bhet/features/preferences/data/models/preferences.dart';
import 'package:bhet/features/profile/data/models/profile_models.dart';
import 'package:bhet/features/profile/presentation/screens/profile_setup_screen.dart';
import 'package:bhet/features/profile/providers/profile_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

void main() {
  group('models parse the real response shapes', () {
    test('GET /me: photos in position order, missing fields kept', () {
      final backend = FakeBackend()
        ..displayName = 'Asha'
        ..photos.addAll([
          {'id': 2, 'url': 'http://x/b.jpg', 'position': 2},
          {'id': 1, 'url': 'http://x/a.jpg', 'position': 1},
        ]);
      final me = MyProfile.fromJson(backend.meJson);
      expect(me.displayName, 'Asha');
      expect(me.photos.map((p) => p.id), [1, 2]);
      expect(me.profileComplete, isFalse);
      expect(me.missing, ['gender', 'intention', 'interests', 'area']);
      expect(me.showArea, isTrue);
    });

    test('a mutual like carries the connection detail', () {
      final detail = FakeBackend().addConnection(cardJson(8, 'Sita'));
      final result = InteractionResult.fromJson({
        'matched': true,
        'connection': detail,
      });
      expect(result.matched, isTrue);
      expect(result.connection!.otherUser.displayName, 'Sita');
      expect(result.connection!.icebreakers, hasLength(2));
      expect(result.connection!.sharedInterests.single.name, 'Hiking');

      expect(InteractionResult.fromJson({'matched': false}).connection, isNull);
    });

    test('a connection row without messages; preferences round-trip', () {
      final row = ConnectionSummary.fromJson({
        'id': 3,
        'intention': 'DATING',
        'status': 'ACTIVE',
        'createdAt': '2026-11-27T09:30:00.000Z',
        'otherUser': {
          'userId': 8,
          'displayName': 'Sita',
          'age': 24,
          'intention': 'DATING',
          'areaLabel': 'Lalitpur',
          'photoUrl': null,
        },
        'lastMessage': null,
        'unreadCount': 0,
      });
      expect(row.intention, Intention.dating);
      expect(row.lastMessage, isNull);
      expect(row.otherUser.photoUrl, isNull);

      final prefs = DiscoveryPreferences.fromJson(
        FakeBackend().preferencesJson,
      );
      expect(prefs.isDefault, isTrue);
      expect(prefs.intentionFilter, IntentionFilter.any);
      expect(prefs.toJson(), {
        'intentionFilter': 'ANY',
        'ageMin': 18,
        'ageMax': 99,
        'maxDistanceKm': null,
        'showGender': null,
      });
    });
  });

  test('setup starts at the step of the first missing field', () {
    expect(ProfileSetupScreen.firstMissingStep(['displayName', 'area']), 0);
    expect(ProfileSetupScreen.firstMissingStep(['gender']), 0);
    expect(ProfileSetupScreen.firstMissingStep(['intention', 'area']), 1);
    expect(ProfileSetupScreen.firstMissingStep(['interests']), 2);
    expect(ProfileSetupScreen.firstMissingStep(['area']), 3);
    expect(ProfileSetupScreen.firstMissingStep([]), 0);
  });

  test('photo URLs on localhost point at the API host instead', () {
    // Tests run with the default API_BASE_URL (http://10.0.2.2:4000/api/v1).
    expect(
      resolveMediaUrl('http://localhost:4000/uploads/a.jpg'),
      'http://10.0.2.2:4000/uploads/a.jpg',
    );
    expect(
      resolveMediaUrl('http://127.0.0.1:4000/uploads/a.jpg?v=2'),
      'http://10.0.2.2:4000/uploads/a.jpg?v=2',
    );
    const real = 'https://cdn.example.test/uploads/a.jpg';
    expect(resolveMediaUrl(real), real);
    expect(resolveMediaUrl('not a url'), 'not a url');
  });

  test('connection times: clock time today, date otherwise', () {
    final now = DateTime(2026, 11, 27, 18);
    expect(shortTime(DateTime(2026, 11, 27, 9, 5), now: now), '09:05');
    expect(shortTime(DateTime(2026, 11, 26, 9, 5), now: now), 'Nov 26');
  });

  group('providers', () {
    test('refresh keeps the current cards visible while it loads', () async {
      final backend = FakeBackend(profileComplete: true)
        ..cards.add(cardJson(7, 'Bikash'));
      final container = testContainer(
        backend.api,
        MemoryKeyValueStore(signedInValues(profileComplete: true)),
      );
      await settledAuth(container);
      final feed = await container.read(discoveryFeedProvider.future);
      expect(feed.cards.single.displayName, 'Bikash');

      final release = Completer<void>();
      backend.api.on('GET', '/discovery', (_) async {
        await release.future;
        return FakeResponse(200, {
          'data': [cardJson(8, 'Sita')],
          'meta': {'nextCursor': null},
        });
      });
      final refreshing = container
          .read(discoveryFeedProvider.notifier)
          .refresh();
      await Future<void>.delayed(Duration.zero);
      final during = container.read(discoveryFeedProvider);
      expect(during.isLoading, isTrue);
      expect(during.value?.cards.single.displayName, 'Bikash');

      release.complete();
      await refreshing;
      expect(
        container.read(discoveryFeedProvider).value?.cards.single.displayName,
        'Sita',
      );
    });

    test('another account on the same phone never sees the previous '
        "user's profile or cards", () async {
      final backend = FakeBackend(profileComplete: true)
        ..cards.add(cardJson(7, 'Bikash'));
      backend.api
        ..on('POST', '/auth/logout', (_) => const FakeResponse(204))
        ..on('POST', '/auth/login', (_) {
          return FakeResponse.data({
            'accessToken': 'access-2',
            'refreshToken': 'refresh-2',
            'user': userJson(id: 2, email: 'bina@example.test'),
            'profileComplete': true,
          });
        });
      final container = testContainer(
        backend.api,
        MemoryKeyValueStore(signedInValues(profileComplete: true)),
      );
      await settledAuth(container);
      // Kept alive between screens, as in the app.
      container.listen(meControllerProvider, (_, _) {});
      container.listen(discoveryFeedProvider, (_, _) {});
      expect((await container.read(meControllerProvider.future)).userId, 1);
      await container.read(discoveryFeedProvider.future);
      expect(backend.api.calls('GET', '/me'), hasLength(1));
      expect(backend.api.calls('GET', '/discovery'), hasLength(1));

      await container.read(authControllerProvider.notifier).logout();
      await container
          .read(authControllerProvider.notifier)
          .login('bina@example.test', 'Sunrise2026');
      expect(container.read(sessionUserIdProvider), 2);

      await container.read(meControllerProvider.future);
      await container.read(discoveryFeedProvider.future);
      expect(backend.api.calls('GET', '/me').length, greaterThan(1));
      expect(backend.api.calls('GET', '/discovery').length, greaterThan(1));
      // The newest requests carry the new account's token.
      expect(
        backend.api.calls('GET', '/me').last.headers['Authorization'],
        'Bearer access-2',
      );
    });

    test('profile completeness changes do not reload the profile', () async {
      final backend = FakeBackend();
      final container = testContainer(
        backend.api,
        MemoryKeyValueStore(signedInValues()),
      );
      await settledAuth(container);
      container.listen(meControllerProvider, (_, _) {});
      await container.read(meControllerProvider.future);

      await container
          .read(authControllerProvider.notifier)
          .setProfileComplete(true);
      await Future<void>.delayed(Duration.zero);
      expect(backend.api.calls('GET', '/me'), hasLength(1));
    });

    test(
      'a failed photo delete keeps the photo and reports the error',
      () async {
        final backend = FakeBackend()
          ..photos.add({'id': 100, 'url': 'http://x/a.jpg', 'position': 1});
        backend.api.on(
          'DELETE',
          '/me/photos/100',
          (_) => FakeResponse.error(404, 'NOT_FOUND', 'Photo not found'),
        );
        final container = testContainer(
          backend.api,
          MemoryKeyValueStore(signedInValues()),
        );
        await settledAuth(container);
        container.listen(meControllerProvider, (_, _) {});
        container.listen(photoEditorProvider, (_, _) {});
        await container.read(meControllerProvider.future);

        final editor = container.read(photoEditorProvider.notifier);
        expect(await editor.remove(100), isNull);
        expect(editor.error?.message, 'Photo not found');
        expect(
          container.read(meControllerProvider).value?.photos.single.id,
          100,
        );
      },
    );
  });
}
