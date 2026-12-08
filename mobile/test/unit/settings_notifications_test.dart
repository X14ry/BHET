import 'dart:convert';

import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/realtime/realtime_client.dart';
import 'package:bhet/core/router/app_router.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/utils/validators.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:bhet/features/notifications/data/models/notification_alert.dart';
import 'package:bhet/features/notifications/data/models/notification_preferences.dart';
import 'package:bhet/features/notifications/providers/notification_providers.dart';
import 'package:bhet/features/safety/data/models/trusted_contact.dart';
import 'package:bhet/features/settings/data/models/data_export.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_backend.dart';
import '../helpers/fake_platform.dart';
import '../helpers/test_app.dart';

void main() {
  group('push data -> screen and topic', () {
    test('each push type opens its screen', () {
      expect(
        routeForPush({'type': 'CHAT_MESSAGE', 'connectionId': '5'}),
        AppRoutes.chat(5),
      );
      expect(
        routeForPush({'type': 'NEW_CONNECTION', 'connectionId': '6'}),
        AppRoutes.chat(6),
      );
      expect(
        routeForPush({'type': 'MEETUP', 'meetupId': '9', 'connectionId': '5'}),
        AppRoutes.meetup(9),
      );
      expect(
        routeForPush({'type': 'SAFETY_CHECKIN', 'meetupId': '9'}),
        AppRoutes.checkin(9),
      );
      expect(
        routeForPush({'type': 'BOOKING_CANCELLED', 'bookingId': '41'}),
        AppRoutes.booking(41),
      );
    });

    test('unknown types or missing ids open nothing', () {
      expect(routeForPush({'type': 'CHAT_MESSAGE'}), isNull);
      expect(routeForPush({'type': 'MEETUP', 'meetupId': 'x'}), isNull);
      expect(routeForPush({'type': 'SOMETHING_NEW', 'meetupId': '1'}), isNull);
      expect(routeForPush(const {}), isNull);
    });

    test('topics follow the type', () {
      expect(topicForPush('CHAT_MESSAGE'), NotificationTopic.messages);
      expect(topicForPush('NEW_CONNECTION'), NotificationTopic.connections);
      expect(topicForPush('MEETUP'), NotificationTopic.meetups);
      expect(topicForPush('SAFETY_CHECKIN'), NotificationTopic.checkins);
      expect(topicForPush('BOOKING_CANCELLED'), NotificationTopic.bookings);
      expect(topicForPush(null), isNull);
    });
  });

  group('live event -> notification', () {
    RealtimeEvent event(String name, Map<String, dynamic> data) =>
        RealtimeEvent(name, data);

    test('a message from the other person, never its text', () {
      final alert = alertForEvent(
        event('chat:message', {
          'connectionId': 5,
          'senderId': 8,
          'body': 'my secret text',
        }),
        1,
      )!;
      expect(alert.topic, NotificationTopic.messages);
      expect(alert.route, AppRoutes.chat(5));
      expect('${alert.title} ${alert.body}', isNot(contains('secret')));
    });

    test('my own message and other events need no notification', () {
      expect(
        alertForEvent(
          event('chat:message', {'connectionId': 5, 'senderId': 1}),
          1,
        ),
        isNull,
      );
      expect(
        alertForEvent(event('chat:typing', {'connectionId': 5}), 1),
        isNull,
      );
      expect(alertForEvent(event('chat:read', {'connectionId': 5}), 1), isNull);
    });

    test('a new connection names the other person', () {
      final alert = alertForEvent(
        event('connection:new', {
          'id': 7,
          'otherUser': {'displayName': 'Sita'},
        }),
        1,
      )!;
      expect(alert.body, S.notifyConnectionBody('Sita'));
      expect(alert.route, AppRoutes.chat(7));
    });

    test('meetups: only changes the other person made', () {
      NotificationAlert? plan(String status, {required bool mine}) =>
          alertForEvent(
            event('meetup:updated', {
              'id': 900,
              'status': status,
              'proposedByMe': mine,
            }),
            1,
          );
      expect(plan('PROPOSED', mine: false)?.body, S.notifyMeetupProposed);
      expect(plan('ACCEPTED', mine: true)?.body, S.notifyMeetupAccepted);
      expect(plan('DECLINED', mine: true)?.body, S.notifyMeetupDeclined);
      expect(plan('PROPOSED', mine: true), isNull);
      expect(plan('ACCEPTED', mine: false), isNull);
      expect(plan('CANCELLED', mine: true), isNull);
      expect(plan('ACCEPTED', mine: true)!.route, AppRoutes.meetup(900));
    });

    test('a safety check-in opens the check-in screen', () {
      final alert = alertForEvent(
        event('meetup:checkin', {'meetupId': 900, 'connectionId': 5}),
        1,
      )!;
      expect(alert.topic, NotificationTopic.checkins);
      expect(alert.title, S.areYouSafe);
      expect(alert.route, AppRoutes.checkin(900));
    });

    test('a cancelled booking says what was refunded and opens it', () {
      final paid = alertForEvent(
        event('booking:cancelled', {'bookingId': 41, 'refundedNpr': 1500}),
        1,
      )!;
      expect(paid.topic, NotificationTopic.bookings);
      expect(paid.title, S.notifyBookingCancelledTitle);
      expect(paid.body, contains('Rs 1,500 is back in your wallet'));
      expect(paid.route, AppRoutes.booking(41));
      final free = alertForEvent(
        event('booking:cancelled', {'bookingId': 42, 'refundedNpr': 0}),
        1,
      )!;
      expect(free.body, S.notifyBookingCancelledBody(0));
      expect(alertForEvent(event('booking:cancelled', {}), 1), isNull);
    });

    test('one notification id per screen', () {
      final a = alertForEvent(
        event('chat:message', {'connectionId': 5, 'senderId': 8}),
        1,
      )!;
      final b = alertForEvent(
        event('chat:message', {'connectionId': 5, 'senderId': 8}),
        1,
      )!;
      expect(a.id, b.id);
      expect(a.id, greaterThanOrEqualTo(0));
    });
  });

  group('notification preferences', () {
    test('default to everything on', () {
      const prefs = NotificationPreferences();
      expect(prefs.push, isTrue);
      for (final topic in NotificationTopic.values) {
        expect(prefs.allows(topic), isTrue);
      }
    });

    test('round-trip through storage; damaged values fall back', () {
      final prefs = const NotificationPreferences()
          .withTopic(NotificationTopic.messages, false)
          .withTopic(NotificationTopic.bookings, false)
          .withPush(false);
      final decoded = NotificationPreferences.decode(prefs.encode());
      expect(decoded, prefs);
      expect(decoded.allows(NotificationTopic.messages), isFalse);
      expect(decoded.allows(NotificationTopic.checkins), isTrue);
      expect(decoded.allows(NotificationTopic.bookings), isFalse);
      // Saved before the Bookings topic existed: it defaults to on.
      expect(
        NotificationPreferences.decode(
          '{"push":true,"messages":true,"connections":true,"meetups":true,"checkins":true}',
        ).allows(NotificationTopic.bookings),
        isTrue,
      );
      expect(decoded.push, isFalse);
      expect(
        NotificationPreferences.decode('not json'),
        const NotificationPreferences(),
      );
      expect(
        NotificationPreferences.decode('[1,2]'),
        const NotificationPreferences(),
      );
    });
  });

  group('tab routes', () {
    test('tabs are opened with go, other screens are pushed', () {
      expect(AppRoutes.isInTabs('/connections/5'), isTrue);
      expect(AppRoutes.isInTabs('/plans'), isTrue);
      expect(AppRoutes.isInTabs(AppRoutes.settings), isTrue);
      expect(AppRoutes.isInTabs('/meetups/9'), isFalse);
      expect(AppRoutes.isInTabs(AppRoutes.checkin(9)), isFalse);
      expect(AppRoutes.isInTabs('/profiles'), isFalse);
      expect(AppRoutes.safetyHelp(9), '/safety?meetup=9');
    });
  });

  group('trusted contact validation (mirrors the server)', () {
    test('name is required, up to 80 characters', () {
      expect(Validators.contactName('  '), S.contactNameRequired);
      expect(Validators.contactName('a' * 81), S.contactNameTooLong);
      expect(Validators.contactName('Didi'), isNull);
    });

    test('phone: optional, separators allowed, 7-15 digits', () {
      expect(Validators.contactPhone(''), isNull);
      expect(Validators.contactPhone('+977 981-234 5678'), isNull);
      expect(Validators.contactPhone('(01) 5551234'), isNull);
      expect(Validators.contactPhone('12345'), S.contactPhoneInvalid);
      expect(Validators.contactPhone('98123abc45'), S.contactPhoneInvalid);
      expect(Validators.contactPhone('1' * 16), S.contactPhoneInvalid);
    });

    test('email: optional, valid when given', () {
      expect(Validators.contactEmail(''), isNull);
      expect(Validators.contactEmail('didi@example.test'), isNull);
      expect(Validators.contactEmail('didi@'), S.emailInvalid);
    });

    test('reach shows phone and email', () {
      const contact = TrustedContact(
        id: 1,
        name: 'Didi',
        phone: '+9779812345678',
        email: 'didi@example.test',
      );
      expect(contact.reach, '+9779812345678 · didi@example.test');
      expect(
        const TrustedContact(id: 2, name: 'Ram', email: 'r@x.test').reach,
        'r@x.test',
      );
    });
  });

  test('data export: dated file name, readable JSON, counts', () {
    final export = DataExport.fromJson({
      'format': 'bhet-export-v1',
      'messages': [
        {'id': 1},
        {'id': 2},
      ],
      'connections': [
        {'id': 5},
      ],
      'photos': <Object>[],
    }, DateTime(2026, 3, 7));
    expect(export.fileName, 'bhet-export-2026-03-07.json');
    final json = jsonDecode(utf8.decode(export.bytes)) as Map;
    expect(json['format'], 'bhet-export-v1');
    expect(export.counts['Messages'], 2);
    expect(export.counts['Connections'], 1);
    expect(export.counts['Trusted contacts'], 0);
    expect(export.sizeLabel, endsWith('bytes'));
  });

  group('push registration', () {
    Future<(FakeBackend, TestPlatform, ProviderContainer)> signedIn({
      required bool pushAvailable,
      Map<String, String> extra = const {},
    }) async {
      final backend = FakeBackend(profileComplete: true);
      final platform = TestPlatform(
        push: FakePushService(available: pushAvailable),
      );
      final container = testContainer(
        backend.api,
        MemoryKeyValueStore({
          ...signedInValues(profileComplete: true),
          ...extra,
        }),
        platform,
      );
      await settledAuth(container);
      return (backend, platform, container);
    }

    test('registers the token when push is available and on', () async {
      final (backend, _, container) = await signedIn(pushAvailable: true);
      await container.read(pushRegistrarProvider.notifier).sync();
      expect(backend.deviceTokens, {'fcm-token-1'});
      expect(container.read(pushRegistrarProvider), 'fcm-token-1');
      final body = backend.api.calls('POST', '/me/device-token').single.data;
      expect(body, {'fcmToken': 'fcm-token-1', 'platform': 'ANDROID'});
    });

    test('does nothing without Firebase', () async {
      final (backend, _, container) = await signedIn(pushAvailable: false);
      await container.read(pushRegistrarProvider.notifier).sync();
      expect(backend.api.calls('POST', '/me/device-token'), isEmpty);
    });

    test('switching push off removes this phone from the server', () async {
      final (backend, _, container) = await signedIn(pushAvailable: true);
      final registrar = container.read(pushRegistrarProvider.notifier);
      await registrar.sync();
      await container
          .read(notificationPreferencesProvider.notifier)
          .setPush(false);
      await registrar.sync();
      expect(backend.deviceTokens, isEmpty);
      expect(backend.api.calls('DELETE', '/me/device-token').single.data, {
        'fcmToken': 'fcm-token-1',
      });
    });

    test('log out removes the token before ending the session', () async {
      final (backend, _, container) = await signedIn(pushAvailable: true);
      backend.api.on('POST', '/auth/logout', (_) => const FakeResponse(204));
      await container.read(pushRegistrarProvider.notifier).sync();
      await container.read(authControllerProvider.notifier).logout();
      expect(backend.deviceTokens, isEmpty);
      final paths = [
        for (final r in backend.api.requests) '${r.method} ${r.path}',
      ];
      expect(
        paths.indexOf('DELETE /me/device-token'),
        lessThan(paths.indexOf('POST /auth/logout')),
      );
      expect(container.read(authControllerProvider), isA<AuthSignedOut>());
    });

    test('a failed registration is not remembered (retried later)', () async {
      final (backend, _, container) = await signedIn(pushAvailable: true);
      backend.api.offline('POST', '/me/device-token');
      await container.read(pushRegistrarProvider.notifier).sync();
      expect(container.read(pushRegistrarProvider), isNull);
    });
  });
}
