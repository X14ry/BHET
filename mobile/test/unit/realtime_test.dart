import 'package:bhet/core/network/api_exception.dart';
import 'package:bhet/core/network/dio_client.dart';
import 'package:bhet/core/network/session_events.dart';
import 'package:bhet/core/realtime/realtime_client.dart';
import 'package:bhet/core/realtime/realtime_providers.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/storage/token_storage.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:bhet/features/meetups/data/models/meetup_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_backend.dart';
import '../helpers/fake_realtime.dart';
import '../helpers/test_app.dart';

void main() {
  group('socket acknowledgements', () {
    test('ok: true gives the result without "ok"', () {
      expect(parseAck({'ok': true, 'connectionId': 5}), {'connectionId': 5});
    });

    test('ok: false becomes the same ApiException as REST', () {
      expect(
        () => parseAck({
          'ok': false,
          'error': {
            'code': 'VALIDATION_ERROR',
            'message': 'Some fields are invalid',
            'details': [
              {'path': 'body', 'message': 'Write a message'},
            ],
          },
        }),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'VALIDATION_ERROR')
              .having((e) => e.kind, 'kind', ApiErrorKind.client)
              .having((e) => e.fieldError('body'), 'field', 'Write a message'),
        ),
      );
      // Server internals are never shown.
      expect(
        () => parseAck({
          'ok': false,
          'error': {'code': 'INTERNAL_ERROR', 'message': 'stack trace'},
        }),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.server,
          ),
        ),
      );
      expect(() => parseAck('nonsense'), throwsA(isA<ApiException>()));
    });
  });

  group('renewing the token for the socket', () {
    late FakeApi api;
    late TokenStorage storage;
    late int refreshes;
    late int expired;

    setUp(() async {
      api = FakeApi();
      final container = testContainer(api);
      storage = container.read(tokenStorageProvider);
      await storage.saveTokens(accessToken: 'old', refreshToken: 'r1');
      refreshes = 0;
      expired = 0;
      final sub = container
          .read(sessionEventsProvider)
          .expired
          .listen((_) => expired++);
      addTearDown(sub.cancel);
      api.on('POST', '/auth/refresh', (_) async {
        refreshes++;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return FakeResponse.data({'accessToken': 'new', 'refreshToken': 'r2'});
      });
      renew = container.read(authInterceptorProvider).renewAccessToken;
    });

    test('parallel renewals share one refresh', () async {
      final tokens = await Future.wait([
        renew('old'),
        renew('old'),
        renew('old'),
      ]);
      expect(tokens, ['new', 'new', 'new']);
      expect(refreshes, 1);
      expect(await storage.readRefreshToken(), 'r2');
    });

    test('a token already renewed by a REST call is used as is', () async {
      await storage.saveTokens(accessToken: 'fresh', refreshToken: 'r9');
      expect(await renew('old'), 'fresh');
      expect(refreshes, 0);
    });

    test('a rejected refresh token ends the session', () async {
      api.on(
        'POST',
        '/auth/refresh',
        (_) => FakeResponse.error(
          401,
          'INVALID_REFRESH_TOKEN',
          'Your session has ended',
        ),
      );
      expect(await renew('old'), isNull);
      await Future<void>.delayed(Duration.zero); // the event is async
      expect(expired, 1);
    });

    test('an unreachable server keeps the session', () async {
      api.offline('POST', '/auth/refresh');
      expect(await renew('old'), isNull);
      await Future<void>.delayed(Duration.zero);
      expect(expired, 0);
    });
  });

  test('one live connection per account: none while signed out, a new one '
      'for another account', () async {
    final created = <FakeRealtime>[];
    final backend = FakeBackend(profileComplete: true);
    backend.api
      ..on('POST', '/auth/logout', (_) => const FakeResponse(204))
      ..on(
        'POST',
        '/auth/login',
        (_) => FakeResponse.data({
          'accessToken': 'a2',
          'refreshToken': 'r2',
          'user': userJson(id: 2, email: 'bina@example.test'),
          'profileComplete': true,
        }),
      );
    final container = ProviderContainer(
      overrides: [
        httpClientAdapterProvider.overrideWithValue(backend.api),
        keyValueStoreProvider.overrideWithValue(
          MemoryKeyValueStore(signedInValues(profileComplete: true)),
        ),
        realtimeFactoryProvider.overrideWithValue((ref) {
          final client = FakeRealtime();
          created.add(client);
          return client;
        }),
      ],
      retry: (retryCount, error) => null,
    );
    addTearDown(container.dispose);
    await settledAuth(container);
    container.listen(realtimeClientProvider, (_, _) {});
    expect(container.read(realtimeClientProvider), same(created.single));
    expect(created.single.connects, 1);

    await container.read(authControllerProvider.notifier).logout();
    expect(
      container.read(realtimeClientProvider),
      isA<DisconnectedRealtimeClient>(),
    );

    await container
        .read(authControllerProvider.notifier)
        .login('bina@example.test', 'Sunrise2026');
    final client = container.read(realtimeClientProvider);
    expect(created, hasLength(2));
    expect(client, same(created.last));
    expect(created.last.connects, 1);
  });

  test('plans parse the server shape, including allowed actions', () {
    final backend = FakeBackend(profileComplete: true)
      ..addConnection(cardJson(8, 'Sita'));
    final plan = backend.otherProposes(500, note: 'By the gate');
    final meetup = Meetup.fromJson({
      'id': plan['id'],
      'connectionId': 500,
      'proposedBy': 8,
      'proposedByMe': false,
      'venue': FakeBackend.venues.first,
      'scheduledAt': '2026-11-28T10:15:00.000Z',
      'note': 'By the gate',
      'status': 'PROPOSED',
      'parentPlanId': null,
      'respondedAt': null,
      'createdAt': '2026-11-27T08:00:00.000Z',
      'allowedActions': ['ACCEPT', 'DECLINE', 'SOMETHING_NEW'],
      'otherUser': {'userId': 8, 'displayName': 'Sita'},
    });
    expect(meetup.allowedActions, {MeetupAction.accept, MeetupAction.decline});
    expect(meetup.awaitingMyAnswer, isTrue);
    expect(meetup.venue.category, VenueCategory.park);
    expect(meetup.venue.area.label, 'Thamel, Kathmandu');
    expect(meetup.otherName, 'Sita');
    expect(meetup.scheduledAt.isUtc, isTrue);
  });
}

late Future<String?> Function(String?) renew;
