import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/router/app_router.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/widgets/offline_banner.dart';
import 'package:bhet/features/chat/presentation/screens/chat_screen.dart';
import 'package:bhet/features/meetups/presentation/screens/checkin_screen.dart';
import 'package:bhet/features/meetups/presentation/screens/meetup_detail_screen.dart';
import 'package:bhet/features/notifications/data/models/notification_preferences.dart';
import 'package:bhet/features/notifications/data/repository/push_service.dart';
import 'package:bhet/features/safety/presentation/screens/safety_center_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_backend.dart';
import '../helpers/fake_platform.dart';
import '../helpers/test_app.dart';

const chatId = 500;
const planId = 900;

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// A connection with Sita and an accepted plan that started 70 minutes ago
/// (so it can be marked completed, like on the server).
FakeBackend backendWithStartedPlan() {
  final backend = FakeBackend(profileComplete: true)
    ..addConnection(cardJson(8, 'Sita'));
  backend.otherProposes(
    chatId,
    status: 'ACCEPTED',
    at: DateTime.now().subtract(const Duration(minutes: 70)),
  );
  return backend;
}

Future<List<String>> pumpAt(
  WidgetTester tester,
  FakeBackend backend,
  String location, {
  TestPlatform? platform,
  Map<String, String> extra = const {},
}) async {
  final shared = <String>[];
  await pumpApp(
    tester,
    api: backend.api,
    store: MemoryKeyValueStore({
      ...signedInValues(profileComplete: true),
      ...extra,
    }),
    sharer: (text, {origin}) async => shared.add(text),
    platform: platform,
  );
  await tester.pumpAndSettle();
  await goTo(tester, location);
  return shared;
}

void main() {
  group('safety check-in', () {
    testWidgets('meetup:checkin opens "Are you safe?" on any screen; '
        '"I\'m safe" completes the plan', (tester) async {
      final backend = backendWithStartedPlan();
      // A full-screen page outside the tabs.
      await pumpAt(tester, backend, '/profile/settings');
      await goTo(tester, '/trusted-contacts');

      backend.realtime.emit('meetup:checkin', {
        'meetupId': planId,
        'connectionId': chatId,
      });
      await tester.pumpAndSettle();
      expect(find.byType(CheckinScreen), findsOneWidget);
      expect(find.text(S.areYouSafe), findsOneWidget);
      expect(find.textContaining('Garden of Dreams'), findsOneWidget);

      await tapVisible(tester, find.text(S.imSafe));
      expect(backend.plans.single['status'], 'COMPLETED');
      expect(find.text(S.gladYouAreSafe), findsOneWidget);
      expect(find.byType(CheckinScreen), findsNothing);
    });

    testWidgets('"I need help" shows the emergency number and shares the '
        'plan', (tester) async {
      final backend = backendWithStartedPlan();
      final shared = await pumpAt(tester, backend, AppRoutes.checkin(planId));
      await tapVisible(tester, find.text(S.needHelp));
      expect(find.byType(SafetyCenterScreen), findsOneWidget);
      expect(find.text(S.getHelpNow), findsOneWidget);
      expect(find.text(S.emergency), findsOneWidget);

      await tapVisible(tester, find.text(S.shareMyPlan));
      expect(shared.single, contains('Garden of Dreams'));
      expect(
        backend.api.calls('GET', '/meetups/$planId/share-text'),
        hasLength(1),
      );
    });

    testWidgets('a plan that is no longer open says so, help still works', (
      tester,
    ) async {
      final backend = backendWithStartedPlan();
      backend.plans.single['status'] = 'CANCELLED';
      await pumpAt(tester, backend, AppRoutes.checkin(planId));
      expect(find.text(S.imSafe), findsNothing);
      expect(find.text(S.checkinNotOpen('Cancelled')), findsOneWidget);
      expect(find.text(S.needHelp), findsOneWidget);
    });

    testWidgets('"Not now" closes the prompt; check-ins switched off never '
        'open it', (tester) async {
      final backend = backendWithStartedPlan();
      await pumpAt(
        tester,
        backend,
        '/plans',
        extra: {
          'settings.notifications': const NotificationPreferences()
              .withTopic(NotificationTopic.checkins, false)
              .encode(),
        },
      );
      backend.realtime.emit('meetup:checkin', {'meetupId': planId});
      await tester.pumpAndSettle();
      expect(find.byType(CheckinScreen), findsNothing);

      // The Plans tab still offers it.
      expect(find.text(S.checkinDueFor('Garden of Dreams')), findsOneWidget);
      await tapVisible(tester, find.text(S.checkIn));
      expect(find.byType(CheckinScreen), findsOneWidget);
      await tapVisible(tester, find.text(S.notNow));
      expect(find.byType(CheckinScreen), findsNothing);
      expect(backend.plans.single['status'], 'ACCEPTED');
    });

    testWidgets('the meetup page offers help once the meetup has started', (
      tester,
    ) async {
      await pumpAt(tester, backendWithStartedPlan(), '/meetups/$planId');
      expect(find.byType(MeetupDetailScreen), findsOneWidget);
      expect(find.text(S.checkinDue), findsOneWidget);
      await tapVisible(tester, find.text(S.needHelp));
      expect(find.text(S.getHelpNow), findsOneWidget);
    });
  });

  group('local notifications (no push configured)', () {
    testWidgets('in the background a message becomes a notification without '
        'its text; tapping it opens the chat', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final platform = TestPlatform();
      await pumpAt(tester, backend, '/discover', platform: platform);

      platform.foreground = false;
      backend.receive(chatId, 'see you at 5, my number is 98...');
      await tester.pumpAndSettle();
      final shown = platform.notifier.shown.single;
      expect(shown.topic, NotificationTopic.messages);
      expect(shown.title, S.notifyMessageTitle);
      expect('${shown.title} ${shown.body}', isNot(contains('98')));
      expect(shown.payload, AppRoutes.chat(chatId));

      platform.foreground = true;
      platform.notifier.tap(shown.payload);
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsOneWidget);
    });

    testWidgets('nothing is shown while the app is open, or for a switched '
        'off topic', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final platform = TestPlatform();
      await pumpAt(
        tester,
        backend,
        '/discover',
        platform: platform,
        extra: {
          'settings.notifications': const NotificationPreferences()
              .withTopic(NotificationTopic.messages, false)
              .encode(),
        },
      );
      backend.receive(chatId, 'Namaste');
      await tester.pumpAndSettle();
      platform.foreground = false;
      backend.receive(chatId, 'Still there?');
      await tester.pumpAndSettle();
      expect(platform.notifier.shown, isEmpty);

      // Meetups are still on.
      backend.otherProposes(chatId);
      await tester.pumpAndSettle();
      expect(platform.notifier.shown.single.body, S.notifyMeetupProposed);
    });

    testWidgets('a notification that started the app opens its screen after '
        'the session is restored', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      backend.otherProposes(chatId);
      final platform = TestPlatform(
        notifier: FakeLocalNotifier()..launchedWith = AppRoutes.meetup(planId),
      );
      await pumpApp(
        tester,
        api: backend.api,
        store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
        platform: platform,
      );
      await tester.pumpAndSettle();
      expect(find.byType(MeetupDetailScreen), findsOneWidget);
    });

    testWidgets('log out clears BHET notifications', (tester) async {
      final backend = FakeBackend(profileComplete: true);
      backend.api.on('POST', '/auth/logout', (_) => const FakeResponse(204));
      final platform = TestPlatform();
      await pumpAt(tester, backend, '/profile', platform: platform);
      await tapVisible(tester, find.text(S.logOut));
      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(S.logOut),
        ),
      );
      expect(platform.notifier.cancelAllCalls, greaterThan(0));
    });
  });

  group('push notifications (Firebase configured)', () {
    testWidgets('the token is registered after sign-in', (tester) async {
      final backend = FakeBackend(profileComplete: true);
      final platform = TestPlatform(push: FakePushService(available: true));
      await pumpAt(tester, backend, '/discover', platform: platform);
      expect(backend.deviceTokens, {'fcm-token-1'});

      platform.push.refreshToken('fcm-token-2');
      await tester.pumpAndSettle();
      expect(backend.deviceTokens, containsAll(['fcm-token-2']));
    });

    testWidgets('a push while the app is open is shown, except for the chat '
        'on screen', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final platform = TestPlatform(push: FakePushService(available: true));
      await pumpAt(tester, backend, '/connections/$chatId', platform: platform);

      platform.push.receive(
        const PushMessage(
          title: 'New message',
          body: 'Sita sent you a message',
          data: {'type': 'CHAT_MESSAGE', 'connectionId': '$chatId'},
        ),
      );
      await tester.pumpAndSettle();
      expect(platform.notifier.shown, isEmpty);

      platform.push.receive(
        const PushMessage(
          title: 'Meetup plan',
          body: 'Sita proposed a meetup',
          data: {'type': 'MEETUP', 'meetupId': '900', 'connectionId': '500'},
        ),
      );
      await tester.pumpAndSettle();
      expect(platform.notifier.shown.single.payload, AppRoutes.meetup(900));
    });

    testWidgets('with push active, background events are left to the system '
        '(no duplicates)', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final platform = TestPlatform(push: FakePushService(available: true));
      await pumpAt(tester, backend, '/discover', platform: platform);
      platform.foreground = false;
      backend.receive(chatId, 'Namaste');
      await tester.pumpAndSettle();
      expect(platform.notifier.shown, isEmpty);
    });

    testWidgets('tapping a push opens the right screen', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      final platform = TestPlatform(push: FakePushService(available: true));
      await pumpAt(tester, backend, '/plans', platform: platform);
      platform.push.open(
        const PushMessage(
          data: {'type': 'NEW_CONNECTION', 'connectionId': '$chatId'},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ChatScreen), findsOneWidget);
    });
  });

  group('Plans tab notification prompt', () {
    testWidgets('explains first, then asks the phone', (tester) async {
      final platform = TestPlatform(
        notifier: FakeLocalNotifier(allowed: false),
      );
      await pumpAt(
        tester,
        backendWithStartedPlan(),
        '/plans',
        platform: platform,
      );
      expect(find.text(S.notificationPromptTitle), findsOneWidget);
      expect(platform.notifier.permissionRequests, 0);
      await tapVisible(tester, find.text(S.allowNotifications));
      expect(platform.notifier.permissionRequests, 1);
      expect(find.text(S.notificationPromptTitle), findsNothing);
    });

    testWidgets('"Not now" hides it for good', (tester) async {
      final platform = TestPlatform(
        notifier: FakeLocalNotifier(allowed: false),
      );
      final backend = backendWithStartedPlan();
      await pumpAt(tester, backend, '/plans', platform: platform);
      await tapVisible(tester, find.text(S.notNow));
      expect(find.text(S.notificationPromptTitle), findsNothing);
      expect(platform.notifier.permissionRequests, 0);
    });
  });

  testWidgets('offline: a banner explains, and goes when back online', (
    tester,
  ) async {
    final platform = TestPlatform();
    await pumpAt(
      tester,
      FakeBackend(profileComplete: true),
      '/plans',
      platform: platform,
    );
    expect(find.byType(OfflineBanner), findsNothing);
    platform.connectivity.set(false);
    await tester.pumpAndSettle();
    expect(find.text(S.offlineBanner), findsOneWidget);
    expect(find.byIcon(Icons.wifi_off), findsOneWidget);
    platform.connectivity.set(true);
    await tester.pumpAndSettle();
    expect(find.byType(OfflineBanner), findsNothing);
  });

  testWidgets('going offline keeps what was typed (screens are not rebuilt)', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true)
      ..addConnection(cardJson(8, 'Sita'));
    final platform = TestPlatform();
    await pumpAt(tester, backend, '/connections/$chatId', platform: platform);
    await tester.enterText(find.byType(TextField), 'half a message');
    platform.connectivity.set(false);
    await tester.pumpAndSettle();
    expect(find.text(S.offlineBanner), findsOneWidget);
    expect(find.text('half a message'), findsOneWidget);
    platform.connectivity.set(true);
    await tester.pumpAndSettle();
    expect(find.text('half a message'), findsOneWidget);
  });
}
