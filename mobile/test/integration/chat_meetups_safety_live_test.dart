// Live test of Phase 8 (real Socket.IO chat, meetups, safety) against a
// REAL running backend. Skipped by default. Run like the other live tests:
//   cd backend && npm run dev
//   cd mobile && flutter test test/integration \
//     --dart-define=LIVE_API_TESTS=true \
//     --dart-define=API_BASE_URL=http://127.0.0.1:4000/api/v1
//
// The expired-token test needs a backend whose access tokens live a few
// seconds (ACCESS_TTL=6s) and LIVE_SHORT_TTL_SECONDS=6.
@TestOn('vm')
library;

import 'package:bhet/core/models/intention.dart';
import 'package:bhet/core/network/api_exception.dart';
import 'package:bhet/core/realtime/realtime_client.dart';
import 'package:bhet/core/realtime/realtime_providers.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/storage/token_storage.dart';
import 'package:bhet/features/auth/data/repository/auth_repository.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:bhet/features/chat/data/repository/chat_repository.dart';
import 'package:bhet/features/chat/providers/chat_controller.dart';
import 'package:bhet/features/connections/data/repository/connections_repository.dart';
import 'package:bhet/features/discovery/data/models/discovery_models.dart';
import 'package:bhet/features/discovery/data/repository/discovery_repository.dart';
import 'package:bhet/features/meetups/data/models/meetup_models.dart';
import 'package:bhet/features/meetups/data/repository/meetups_repository.dart';
import 'package:bhet/features/profile/data/repository/catalog_repository.dart';
import 'package:bhet/features/profile/data/repository/profile_repository.dart';
import 'package:bhet/features/safety/data/models/safety_models.dart';
import 'package:bhet/features/safety/data/repository/safety_repository.dart';
import 'package:bhet/features/safety/providers/safety_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

const _live = bool.fromEnvironment('LIVE_API_TESTS');
const _shortTtl = int.fromEnvironment('LIVE_SHORT_TTL_SECONDS');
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
      'live.${name.toLowerCase()}.${DateTime.now().microsecondsSinceEpoch}@example.test';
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

  /// Opens the live connection and waits until it is up.
  Future<RealtimeClient> online() async {
    final client = read(realtimeClientProvider);
    container.listen(realtimeClientProvider, (_, _) {});
    await _until(() => client.status == RealtimeStatus.connected);
    return client;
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

/// Like each other until there is a connection.
Future<int> _match(_Phone a, _Phone b) async {
  await a
      .read(discoveryRepositoryProvider)
      .interact(b.id, InteractionType.like);
  final result = await b
      .read(discoveryRepositoryProvider)
      .interact(a.id, InteractionType.like);
  expect(result.matched, isTrue);
  return result.connection!.id;
}

void main() {
  group(
    'chat, meetups and safety against the live backend',
    skip: _live ? false : 'set --dart-define=LIVE_API_TESTS=true',
    () {
      final asha = _Phone('Asha');
      final bina = _Phone('Bina');
      late int connectionId;
      tearDownAll(() {
        asha.container.dispose();
        bina.container.dispose();
      });

      test('two new users match and both connect over Socket.IO', () async {
        await asha.signUpWithProfile();
        await bina.signUpWithProfile();
        final binaSocket = await bina.online();
        final newConnection = binaSocket.events.firstWhere(
          (e) => e.name == 'connection:new',
        );
        await asha.online();
        connectionId = await _match(asha, bina);
        // The other side hears about the match live.
        final event = await newConnection.timeout(const Duration(seconds: 5));
        expect(event.data['id'], connectionId);
      });

      test('a message goes over the socket and arrives live, with typing '
          'and a read receipt', () async {
        final ashaChat = chatControllerProvider(connectionId);
        final binaChat = chatControllerProvider(connectionId);
        asha.container.listen(ashaChat, (_, _) {});
        bina.container.listen(binaChat, (_, _) {});
        await asha.read(ashaChat.future);
        await bina.read(binaChat.future);
        // Give both sockets time to join the room (needed for typing).
        await Future<void>.delayed(const Duration(milliseconds: 300));

        asha.read(ashaChat.notifier).typing();
        await _until(() => bina.read(binaChat).value!.otherTyping);

        await asha.read(ashaChat.notifier).send('Namaste Bina!');
        final mine = asha.read(ashaChat).value!;
        expect(mine.pending, isEmpty, reason: 'confirmed by the ack');
        expect(mine.messages.single.body, 'Namaste Bina!');
        expect(mine.messages.single.clientId, isNotNull);

        await _until(() => bina.read(binaChat).value!.messages.isNotEmpty);
        expect(
          bina.read(binaChat).value!.messages.single.body,
          'Namaste Bina!',
        );
        expect(bina.read(binaChat).value!.otherTyping, isFalse);

        // Bina's open chat marks it read; Asha sees "Seen".
        await _until(() => asha.read(ashaChat).value!.seenMessageId != null);
        expect(
          asha.read(ashaChat).value!.seenMessageId,
          mine.messages.single.id,
        );
      });

      test('a REST retry with the same client id is stored once', () async {
        final repo = asha.read(chatRepositoryProvider);
        final clientId = ChatController.newClientId();
        final first = await repo.send(connectionId, 'Sent twice?', clientId);
        final again = await repo.send(connectionId, 'Sent twice?', clientId);
        expect(again.id, first.id);
        final page = await repo.history(connectionId);
        expect(
          page.messages.where((m) => m.clientId == clientId),
          hasLength(1),
        );
      });

      test('plan at a public venue: propose, accept, share', () async {
        final meetups = asha.read(meetupsRepositoryProvider);
        final venues = await meetups.venues();
        expect(venues, isNotEmpty);
        final parks = await meetups.venues(category: VenueCategory.park);
        expect(parks.every((v) => v.category == VenueCategory.park), isTrue);

        final updated = bina
            .read(realtimeClientProvider)
            .events
            .firstWhere((e) => e.name == 'meetup:updated');
        final plan = await meetups.propose(
          connectionId: connectionId,
          venueId: venues.first.id,
          scheduledAt: DateTime.now().add(const Duration(days: 2)),
          note: 'By the main gate',
        );
        expect(plan.status, MeetupStatus.proposed);
        expect(plan.allowedActions, {MeetupAction.cancel});
        expect(plan.scheduledAt.isUtc, isTrue);
        final event = await updated.timeout(const Duration(seconds: 5));
        expect(event.data['id'], plan.id);

        final binaPlans = await bina
            .read(meetupsRepositoryProvider)
            .forConnection(connectionId);
        final theirs = binaPlans.firstWhere((p) => p.id == plan.id);
        expect(theirs.awaitingMyAnswer, isTrue);
        final accepted = await bina
            .read(meetupsRepositoryProvider)
            .act(plan.id, MeetupAction.accept);
        expect(accepted.status, MeetupStatus.accepted);

        final mine = await meetups.forMine();
        expect(mine.single.otherName, 'Bina');
        final text = await meetups.shareText(plan.id);
        expect(text, startsWith('BHET meetup plan (shared for safety)'));
        expect(text, contains(venues.first.name));
        expect(text, contains('Bina'));
      });

      test('report, then block: both chats end live; unblock', () async {
        final safety = asha.read(safetyRepositoryProvider);
        final reasons = await safety.reportReasons();
        expect(reasons.map((r) => r.code), contains('LOCATION_PRESSURE'));
        expect(
          await safety.report(
            userId: bina.id,
            reason: 'OTHER',
            details: 'Live test report',
            connectionId: connectionId,
          ),
          isFalse,
        );

        final ashaChat = chatControllerProvider(connectionId);
        final binaChat = chatControllerProvider(connectionId);
        final target = SafetyTarget(
          userId: bina.id,
          displayName: 'Bina',
          connectionId: connectionId,
        );
        asha.container.listen(safetyActionsProvider, (_, _) {});
        expect(
          await asha.read(safetyActionsProvider.notifier).block(target),
          isTrue,
        );
        await _until(() => asha.read(ashaChat).value!.ended);
        await _until(() => bina.read(binaChat).value!.ended);
        // The blocker is told; the blocked person only sees "ended".
        expect(asha.read(ashaChat).value!.endedReason, 'BLOCKED');
        expect(bina.read(binaChat).value!.endedReason, 'UNMATCHED');

        expect((await safety.blocks()).single.userId, bina.id);
        final list = await asha.read(connectionsRepositoryProvider).list();
        expect(list.where((c) => c.id == connectionId), isEmpty);
        // Planned meetups with them are cancelled.
        expect(await asha.read(meetupsRepositoryProvider).forMine(), isEmpty);

        await safety.unblock(bina.id);
        expect(await safety.blocks(), isEmpty);
      });
    },
  );

  test(
    'an expired token on the socket is renewed and it connects',
    skip: _live && _shortTtl > 0
        ? false
        : 'needs ACCESS_TTL=6s and --dart-define=LIVE_SHORT_TTL_SECONDS=6',
    () async {
      final phone = _Phone('Chandra');
      addTearDown(phone.container.dispose);
      await phone.signUpWithProfile();
      final storage = phone.read(tokenStorageProvider);
      final before = await storage.readAccessToken();
      // Let the access token expire before the socket first connects.
      await Future<void>.delayed(Duration(seconds: _shortTtl + 2));
      final client = await phone.online();
      expect(client.status, RealtimeStatus.connected);
      expect(await storage.readAccessToken(), isNot(before));
      // An authenticated round trip: the server checks the (foreign) chat.
      await expectLater(
        client.request('chat:join', {'connectionId': 1}),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            'CONNECTION_NOT_FOUND',
          ),
        ),
      );
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
