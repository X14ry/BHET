// Unit tests for every repository: the request each method sends (method,
// path, query, body, auth) and how it reads the server's answer, in the
// shapes documented in backend/docs/API.md. Errors must always arrive as an
// ApiException with the server's code, never as a raw DioException.

import 'package:bhet/core/models/intention.dart';
import 'package:bhet/core/network/api_exception.dart';
import 'package:bhet/core/network/auth_interceptor.dart';
import 'package:bhet/features/auth/data/models/auth_models.dart';
import 'package:bhet/features/auth/data/repository/auth_repository.dart';
import 'package:bhet/features/chat/data/repository/chat_repository.dart';
import 'package:bhet/features/connections/data/repository/connections_repository.dart';
import 'package:bhet/features/discovery/data/models/discovery_models.dart';
import 'package:bhet/features/discovery/data/repository/discovery_repository.dart';
import 'package:bhet/features/meetups/data/models/meetup_models.dart';
import 'package:bhet/features/meetups/data/repository/meetups_repository.dart';
import 'package:bhet/features/notifications/data/repository/device_token_repository.dart';
import 'package:bhet/features/preferences/data/models/preferences.dart';
import 'package:bhet/features/preferences/data/repository/preferences_repository.dart';
import 'package:bhet/features/profile/data/repository/catalog_repository.dart';
import 'package:bhet/features/profile/data/repository/profile_repository.dart';
import 'package:bhet/features/safety/data/repository/safety_repository.dart';
import 'package:bhet/features/safety/data/repository/trusted_contacts_repository.dart';
import 'package:bhet/features/settings/data/repository/account_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_backend.dart';

Dio dioFor(FakeApi api) => Dio()..httpClientAdapter = api;

/// The single request sent to `method path`.
RequestOptions only(FakeApi api, String method, String path) =>
    api.calls(method, path).single;

bool isPublic(RequestOptions request) =>
    request.extra[AuthInterceptor.skipAuth] == true;

Matcher apiError(String code, [int? status]) => isA<ApiException>()
    .having((e) => e.code, 'code', code)
    .having((e) => e.statusCode, 'statusCode', status ?? anything);

void main() {
  group('AuthRepository', () {
    late FakeApi api;
    late AuthRepository repo;
    setUp(() {
      api = FakeApi();
      repo = AuthRepository(dioFor(api));
    });

    test('register trims the email, sends the date, reads devOtp', () async {
      api.on(
        'POST',
        '/auth/register',
        (_) => FakeResponse.data({'devOtp': '123456'}, status: 201),
      );
      final sent = await repo.register(
        email: '  asha@example.test ',
        password: 'Secret123',
        dateOfBirth: '2000-05-17',
      );
      expect(sent.devOtp, '123456');
      final request = only(api, 'POST', '/auth/register');
      expect(request.data, {
        'email': 'asha@example.test',
        'password': 'Secret123',
        'dateOfBirth': '2000-05-17',
      });
      expect(isPublic(request), isTrue);
    });

    test(
      'login returns the session; a refusal keeps the server code',
      () async {
        api.on('POST', '/auth/login', (_) => FakeResponse.data(sessionJson()));
        final session = await repo.login(
          email: 'asha@example.test',
          password: 'Secret123',
        );
        expect(session.accessToken, 'access-1');
        expect(session.refreshToken, 'refresh-1');
        expect(session.user.email, 'asha@example.test');
        expect(session.profileComplete, isFalse);
        expect(isPublic(only(api, 'POST', '/auth/login')), isTrue);

        api.on(
          'POST',
          '/auth/login',
          (_) => FakeResponse.error(
            403,
            'EMAIL_NOT_VERIFIED',
            'Verify your email first',
          ),
        );
        await expectLater(
          repo.login(email: 'asha@example.test', password: 'Secret123'),
          throwsA(apiError('EMAIL_NOT_VERIFIED', 403)),
        );
      },
    );

    test(
      'codes: verify, resend, forgot and reset send the documented bodies',
      () async {
        for (final path in ['/auth/verify-email', '/auth/reset-password']) {
          api.on('POST', path, (_) => FakeResponse.data({'ok': true}));
        }
        for (final path in ['/auth/resend-otp', '/auth/forgot-password']) {
          api.on('POST', path, (_) => FakeResponse.data(<String, dynamic>{}));
        }

        await repo.verifyEmail(email: 'a@b.test ', code: ' 123456 ');
        expect(only(api, 'POST', '/auth/verify-email').data, {
          'email': 'a@b.test',
          'otp': '123456',
        });

        final resent = await repo.resendCode(
          email: 'a@b.test',
          purpose: OtpPurpose.resetPassword,
        );
        expect(resent.devOtp, isNull); // only development servers return it
        expect(only(api, 'POST', '/auth/resend-otp').data, {
          'email': 'a@b.test',
          'purpose': 'RESET_PASSWORD',
        });

        await repo.forgotPassword(' a@b.test');
        expect(only(api, 'POST', '/auth/forgot-password').data, {
          'email': 'a@b.test',
        });

        await repo.resetPassword(
          email: 'a@b.test',
          code: '654321',
          newPassword: 'NewSecret1',
        );
        expect(only(api, 'POST', '/auth/reset-password').data, {
          'email': 'a@b.test',
          'otp': '654321',
          'newPassword': 'NewSecret1',
        });
        for (final request in api.requests) {
          expect(isPublic(request), isTrue, reason: request.path);
        }
      },
    );

    test(
      'logout is public; change password is signed in and returns tokens',
      () async {
        api
          ..on('POST', '/auth/logout', (_) => const FakeResponse(204))
          ..on(
            'POST',
            '/auth/change-password',
            (_) => FakeResponse.data({
              'accessToken': 'access-2',
              'refreshToken': 'refresh-2',
            }),
          );
        await repo.logout('refresh-1');
        expect(only(api, 'POST', '/auth/logout').data, {
          'refreshToken': 'refresh-1',
        });
        expect(isPublic(only(api, 'POST', '/auth/logout')), isTrue);

        final tokens = await repo.changePassword(
          currentPassword: 'Secret123',
          newPassword: 'NewSecret1',
        );
        expect(tokens.accessToken, 'access-2');
        expect(tokens.refreshToken, 'refresh-2');
        final change = only(api, 'POST', '/auth/change-password');
        expect(isPublic(change), isFalse);
        expect(change.data, {
          'currentPassword': 'Secret123',
          'newPassword': 'NewSecret1',
        });
      },
    );

    test('no connection becomes NETWORK_ERROR', () async {
      api.offline('POST', '/auth/login');
      await expectLater(
        repo.login(email: 'a@b.test', password: 'x'),
        throwsA(apiError('NETWORK_ERROR')),
      );
    });
  });

  group('ProfileRepository and CatalogRepository', () {
    test(
      'fetchMe reads account, profile, interests and missing fields',
      () async {
        final backend = FakeBackend(profileComplete: true);
        final me = await ProfileRepository(dioFor(backend.api)).fetchMe();
        expect(me.displayName, 'Asha');
        expect(me.intention, Intention.friends);
        expect(me.area?.id, 1);
        expect(me.interests.map((i) => i.id), [1, 2, 3]);
        expect(me.profileComplete, isTrue);
        expect(me.missing, isEmpty);
      },
    );

    test(
      'updateProfile sends only the given fields; clearBio sends null',
      () async {
        final backend = FakeBackend(profileComplete: true);
        final repo = ProfileRepository(dioFor(backend.api));

        final me = await repo.updateProfile(intention: Intention.dating);
        expect(backend.api.calls('PUT', '/me/profile').last.data, {
          'intention': 'DATING',
        });
        expect(me.intention, Intention.dating);

        await repo.updateProfile(clearBio: true, showArea: false);
        expect(backend.api.calls('PUT', '/me/profile').last.data, {
          'bio': null,
          'showArea': false,
        });
      },
    );

    test('interests, photo upload (multipart), reorder and delete', () async {
      final backend = FakeBackend(profileComplete: true);
      final repo = ProfileRepository(dioFor(backend.api));

      final me = await repo.setInterests([4, 5, 6]);
      expect(me.interests.map((i) => i.id), [4, 5, 6]);

      final photo = await repo.uploadPhoto(
        PickedPhoto(bytes: Uint8List(16), filename: 'beach.PNG'),
      );
      expect(photo.position, 1); // positions start at 1 (docs/API.md)
      final form = only(backend.api, 'POST', '/me/photos').data as FormData;
      final file = form.files.single;
      expect(file.key, 'photo');
      expect(file.value.filename, 'beach.PNG');
      expect(file.value.contentType.toString(), 'image/png');

      final second = await repo.uploadPhoto(
        PickedPhoto(bytes: Uint8List(16), filename: 'me.heic'),
      );
      // Unknown extensions are sent as JPEG; the server checks the bytes.
      expect(
        (backend.api.calls('POST', '/me/photos').last.data as FormData)
            .files
            .single
            .value
            .contentType
            .toString(),
        'image/jpeg',
      );

      await repo.reorderPhotos([second.id, photo.id]);
      expect(only(backend.api, 'PUT', '/me/photos/order').data, {
        'photoIds': [second.id, photo.id],
      });

      await repo.deletePhoto(photo.id);
      expect(
        backend.api.calls('DELETE', '/me/photos/${photo.id}'),
        hasLength(1),
      );
      expect(backend.photos.map((p) => p['id']), [second.id]);
    });

    test('catalogs are public requests', () async {
      final backend = FakeBackend();
      final repo = CatalogRepository(dioFor(backend.api));
      expect(await repo.interests(), hasLength(FakeBackend.interests.length));
      expect((await repo.areas()).first.city, isNotEmpty);
      expect(
        (await repo.genders()).map((g) => g.code),
        contains('PREFER_NOT_TO_SAY'),
      );
      for (final request in backend.api.requests) {
        expect(isPublic(request), isTrue, reason: request.path);
      }
    });
  });

  group('PreferencesRepository', () {
    test('fetch reads defaults; save sends the whole object', () async {
      final backend = FakeBackend(profileComplete: true);
      final repo = PreferencesRepository(dioFor(backend.api));

      final defaults = await repo.fetch();
      expect(defaults.isDefault, isTrue);
      expect(defaults.ageMin, 18);
      expect(defaults.maxDistanceKm, isNull); // anywhere

      final saved = await repo.save(
        const DiscoveryPreferences(
          intentionFilter: IntentionFilter.dating,
          ageMin: 21,
          ageMax: 30,
          maxDistanceKm: 10,
          showGender: ['WOMAN'],
        ),
      );
      expect(only(backend.api, 'PUT', '/me/preferences').data, {
        'intentionFilter': 'DATING',
        'ageMin': 21,
        'ageMax': 30,
        'maxDistanceKm': 10,
        'showGender': ['WOMAN'],
      });
      expect(saved.isDefault, isFalse);
      expect(saved.intentionFilter, IntentionFilter.dating);
    });
  });

  group('DiscoveryRepository', () {
    test('fetch passes the cursor and reads whyShown and nextCursor', () async {
      final api = FakeApi()
        ..on('GET', '/discovery', (request) {
          return FakeResponse(200, {
            'data': [
              cardJson(
                7,
                'Bikash',
                whyShown: 'Also looking for friends. You both like Hiking.',
              ),
            ],
            'meta': {'nextCursor': 'abc'},
          });
        });
      final repo = DiscoveryRepository(dioFor(api));

      final page = await repo.fetch();
      expect(page.nextCursor, 'abc');
      final card = page.cards.single;
      expect(card.displayName, 'Bikash');
      expect(card.intention, Intention.friends);
      expect(card.whyShown, 'Also looking for friends. You both like Hiking.');
      expect(card.distanceBand, 'Within 5 km');
      expect(card.sharedInterests.single.name, 'Hiking');
      expect(api.requests.last.queryParameters, {'limit': 10});

      await repo.fetch(cursor: 'abc', limit: 5);
      expect(api.requests.last.queryParameters, {'limit': 5, 'cursor': 'abc'});
    });

    test(
      'interact sends the type; a mutual like carries the connection',
      () async {
        final backend = FakeBackend(profileComplete: true)
          ..cards.add(cardJson(7, 'Bikash'))
          ..likedMe.add(7);
        final repo = DiscoveryRepository(dioFor(backend.api));

        final result = await repo.interact(7, InteractionType.like);
        expect(only(backend.api, 'POST', '/interactions').data, {
          'toUserId': 7,
          'type': 'LIKE',
        });
        expect(result.matched, isTrue);
        expect(result.connection?.otherUser.displayName, 'Bikash');
      },
    );

    test('the daily like limit arrives as its server code', () async {
      final api = FakeApi()
        ..on(
          'POST',
          '/interactions',
          (_) => FakeResponse.error(
            429,
            'LIKE_LIMIT_REACHED',
            'You have reached today\'s like limit',
          ),
        );
      await expectLater(
        DiscoveryRepository(dioFor(api)).interact(7, InteractionType.like),
        throwsA(apiError('LIKE_LIMIT_REACHED', 429)),
      );
    });
  });

  group('ConnectionsRepository and ChatRepository', () {
    test('list and detail', () async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final repo = ConnectionsRepository(dioFor(backend.api));
      final list = await repo.list();
      expect(list.single.id, 500);
      expect(list.single.otherUser.displayName, 'Sita');
      final detail = await repo.detail(500);
      expect(detail.otherUser.userId, 8);
      expect(detail.icebreakers, isNotEmpty);
    });

    test('history pages with before; send carries the client id', () async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final repo = ChatRepository(dioFor(backend.api));

      final sent = await repo.send(500, 'Namaste!', 'client-1');
      expect(only(backend.api, 'POST', '/connections/500/messages').data, {
        'body': 'Namaste!',
        'clientId': 'client-1',
      });
      expect(sent.body, 'Namaste!');
      expect(sent.senderId, FakeBackend.myId);

      final page = await repo.history(500);
      expect(page.messages.map((m) => m.body), contains('Namaste!'));
      expect(
        backend.api
            .calls('GET', '/connections/500/messages')
            .last
            .queryParameters,
        {'limit': 30},
      );
      await repo.history(500, before: sent.id, limit: 20);
      expect(
        backend.api
            .calls('GET', '/connections/500/messages')
            .last
            .queryParameters,
        {'limit': 20, 'before': sent.id},
      );
    });

    test('markRead sends upToMessageId only when given', () async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final repo = ChatRepository(dioFor(backend.api));
      final incoming = backend.receive(500, 'Hi');
      await repo.markRead(500, upToMessageId: incoming['id'] as int);
      await repo.markRead(500);
      final calls = backend.api.calls('POST', '/connections/500/read');
      expect(calls.first.data, {'upToMessageId': incoming['id']});
      expect(calls.last.data, <String, dynamic>{});
    });
  });

  group('MeetupsRepository', () {
    test('venues are filtered by area and category', () async {
      final backend = FakeBackend(profileComplete: true);
      final repo = MeetupsRepository(dioFor(backend.api));
      final all = await repo.venues();
      expect(all, isNotEmpty);
      expect(backend.api.requests.last.queryParameters, isEmpty);
      final parks = await repo.venues(areaId: 2, category: VenueCategory.park);
      expect(backend.api.requests.last.queryParameters, {
        'areaId': 2,
        'category': 'PARK',
      });
      expect(parks.every((v) => v.category == VenueCategory.park), isTrue);
    });

    test('propose sends UTC, a trimmed note, and no empty note', () async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final repo = MeetupsRepository(dioFor(backend.api));
      final at = DateTime.now().add(const Duration(days: 1));

      final plan = await repo.propose(
        connectionId: 500,
        venueId: 1,
        scheduledAt: at,
        note: '  Red jacket  ',
      );
      final body =
          backend.api.calls('POST', '/connections/500/meetups').last.data
              as Map;
      expect(body['venueId'], 1);
      expect(body['note'], 'Red jacket');
      expect(body['scheduledAt'], at.toUtc().toIso8601String());
      expect(body['scheduledAt'] as String, endsWith('Z'));
      expect(body.containsKey('replacesPlanId'), isFalse);
      expect(plan.status, MeetupStatus.proposed);
      expect(plan.proposedByMe, isTrue);
      expect(plan.allowedActions, contains(MeetupAction.cancel));

      await repo.propose(
        connectionId: 500,
        venueId: 2,
        scheduledAt: at,
        note: '   ',
        replacesPlanId: plan.id,
      );
      final change =
          backend.api.calls('POST', '/connections/500/meetups').last.data
              as Map;
      expect(change.containsKey('note'), isFalse);
      expect(change['replacesPlanId'], plan.id);
    });

    test('lists, act, and plain-text share', () async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final theirs = backend.otherProposes(500);
      final id = theirs['id'] as int;
      final repo = MeetupsRepository(dioFor(backend.api));

      expect((await repo.forConnection(500)).single.id, id);
      final mine = await repo.forMine();
      expect(backend.api.requests.last.queryParameters, {
        'status': 'PROPOSED,ACCEPTED',
      });
      expect(mine.single.otherName, 'Sita');

      // Sharing is only for accepted plans.
      await expectLater(
        repo.shareText(id),
        throwsA(apiError('SHARE_NOT_AVAILABLE', 409)),
      );

      final accepted = await repo.act(id, MeetupAction.accept);
      expect(only(backend.api, 'PATCH', '/meetups/$id').data, {
        'action': 'ACCEPT',
      });
      expect(accepted.status, MeetupStatus.accepted);
      expect((await repo.get(id)).status, MeetupStatus.accepted);

      // The real server answers text/plain, not the JSON envelope.
      backend.api.on(
        'GET',
        '/meetups/$id/share-text',
        (_) => FakeResponse.text('BHET meetup plan (shared for safety)\nSita'),
      );
      expect(
        await repo.shareText(id),
        'BHET meetup plan (shared for safety)\nSita',
      );
    });
  });

  group('SafetyRepository', () {
    test('report reasons are public', () async {
      final backend = FakeBackend(profileComplete: true);
      final reasons = await SafetyRepository(dioFor(backend.api))
          .reportReasons();
      expect(reasons.map((r) => r.code), contains('LOCATION_PRESSURE'));
      expect(isPublic(backend.api.requests.single), isTrue);
    });

    test('block, list blocks, unblock', () async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final repo = SafetyRepository(dioFor(backend.api));
      await repo.block(8);
      expect(only(backend.api, 'POST', '/safety/block').data, {'userId': 8});
      final blocks = await repo.blocks();
      expect(blocks.single.userId, 8);
      expect(blocks.single.displayName, 'Sita');
      await repo.unblock(8);
      expect(backend.api.calls('DELETE', '/safety/block/8'), hasLength(1));
      expect(await repo.blocks(), isEmpty);
    });

    test(
      'report: trimmed details, optional fields left out, returns blocked',
      () async {
        final backend = FakeBackend(profileComplete: true)
          ..addConnection(cardJson(8, 'Sita'));
        final repo = SafetyRepository(dioFor(backend.api));

        final blocked = await repo.report(
          userId: 8,
          reason: 'HARASSMENT',
          details: '  Rude messages ',
          connectionId: 500,
          alsoBlock: true,
        );
        expect(backend.api.calls('POST', '/safety/report').last.data, {
          'userId': 8,
          'reason': 'HARASSMENT',
          'details': 'Rude messages',
          'connectionId': 500,
          'alsoBlock': true,
        });
        expect(blocked, isTrue);

        final notBlocked = await repo.report(
          userId: 9,
          reason: 'SPAM',
          details: '  ',
        );
        expect(backend.api.calls('POST', '/safety/report').last.data, {
          'userId': 9,
          'reason': 'SPAM',
        });
        expect(notBlocked, isFalse);
      },
    );

    test('unmatch deletes the connection', () async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      await SafetyRepository(dioFor(backend.api)).unmatch(500);
      expect(backend.api.calls('DELETE', '/connections/500'), hasLength(1));
      expect(backend.connections, isEmpty);
    });

    test('the report limit arrives as its server code', () async {
      final api = FakeApi()
        ..on(
          'POST',
          '/safety/report',
          (_) => FakeResponse.error(
            429,
            'RATE_LIMITED',
            'Too many reports. Try again later.',
          ),
        );
      await expectLater(
        SafetyRepository(dioFor(api)).report(userId: 8, reason: 'SPAM'),
        throwsA(apiError('RATE_LIMITED', 429)),
      );
    });
  });

  group('TrustedContactsRepository', () {
    test('add trims, leaves out empty fields; list and remove', () async {
      final backend = FakeBackend(profileComplete: true);
      final repo = TrustedContactsRepository(dioFor(backend.api));

      final added = await repo.add(name: ' Didi ', phone: ' 98123 45678 ');
      expect(only(backend.api, 'POST', '/me/trusted-contacts').data, {
        'name': 'Didi',
        'phone': '98123 45678',
      });
      expect(added.name, 'Didi');
      expect((await repo.list()).single.id, added.id);

      await repo.add(name: 'Dai', phone: '', email: 'dai@example.test');
      expect(backend.api.calls('POST', '/me/trusted-contacts').last.data, {
        'name': 'Dai',
        'email': 'dai@example.test',
      });

      await repo.remove(added.id);
      expect((await repo.list()).map((c) => c.name), ['Dai']);
    });

    test('field errors from the server are kept', () async {
      final api = FakeApi()
        ..on(
          'POST',
          '/me/trusted-contacts',
          (_) => FakeResponse.error(
            422,
            'VALIDATION_ERROR',
            'Check the highlighted fields',
            details: [
              {'path': 'phone', 'message': 'Enter a valid phone number'},
            ],
          ),
        );
      try {
        await TrustedContactsRepository(dioFor(api))
            .add(name: 'Didi', phone: '12');
        fail('should throw');
      } on ApiException catch (error) {
        expect(error.code, 'VALIDATION_ERROR');
        expect(error.details.single.path, 'phone');
        expect(error.details.single.message, 'Enter a valid phone number');
      }
    });
  });

  group('DeviceTokenRepository', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('register names the platform; unregister sends the token', () async {
      final backend = FakeBackend(profileComplete: true);
      final repo = DeviceTokenRepository(dioFor(backend.api));

      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await repo.register('token-a');
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await repo.register('token-b');
      final calls = backend.api.calls('POST', '/me/device-token');
      expect(calls.first.data, {'fcmToken': 'token-a', 'platform': 'ANDROID'});
      expect(calls.last.data, {'fcmToken': 'token-b', 'platform': 'IOS'});
      expect(backend.deviceTokens, {'token-a', 'token-b'});

      await repo.unregister('token-a');
      expect(only(backend.api, 'DELETE', '/me/device-token').data, {
        'fcmToken': 'token-a',
      });
      expect(backend.deviceTokens, {'token-b'});
    });
  });

  group('AccountRepository', () {
    test('export returns the data object', () async {
      final backend = FakeBackend(profileComplete: true);
      final data = await AccountRepository(dioFor(backend.api)).exportData();
      expect(data.keys, contains('account'));
      expect(data.toString(), isNot(contains('password')));
    });

    test('delete sends the password; a wrong one is WRONG_PASSWORD', () async {
      final api = FakeApi()
        ..on('DELETE', '/me', (request) {
          final password = (request.data as Map)['password'];
          return password == 'Secret123'
              ? const FakeResponse(204)
              : FakeResponse.error(400, 'WRONG_PASSWORD', 'Wrong password');
        });
      final repo = AccountRepository(dioFor(api));
      await expectLater(
        repo.deleteAccount('nope'),
        throwsA(apiError('WRONG_PASSWORD', 400)),
      );
      await repo.deleteAccount('Secret123');
      expect(api.calls('DELETE', '/me').last.data, {'password': 'Secret123'});
    });
  });

  test('a 5xx never shows the server text, only a friendly message', () async {
    final api = FakeApi()
      ..on(
        'GET',
        '/connections',
        (_) => FakeResponse.error(500, 'INTERNAL', 'SQL syntax error near x'),
      );
    try {
      await ConnectionsRepository(dioFor(api)).list();
      fail('should throw');
    } on ApiException catch (error) {
      expect(error.statusCode, 500);
      expect(error.message, isNot(contains('SQL')));
    }
  });
}
