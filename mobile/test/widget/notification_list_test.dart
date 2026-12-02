import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/chat/presentation/screens/chat_screen.dart';
import 'package:bhet/features/discovery/presentation/screens/discover_screen.dart';
import 'package:bhet/features/meetups/presentation/screens/plan_meetup_screen.dart';
import 'package:bhet/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> pumpAt(
  WidgetTester tester,
  FakeBackend backend,
  String location,
) async {
  await pumpApp(
    tester,
    api: backend.api,
    store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
  );
  await tester.pumpAndSettle();
  await goTo(tester, location);
}

String get nowIso => DateTime.now().toUtc().toIso8601String();

void main() {
  group('Notifications', () {
    testWidgets('the bell and Profile show the unread count; the list '
        'groups Today and Earlier', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      backend
        ..addNotification(
          id: 1,
          type: 'NEW_CONNECTION',
          title: "It's mutual!",
          body: 'You and Sita are now connected',
          connectionId: 500,
          read: true,
        )
        ..addNotification(
          id: 2,
          body: 'Sita sent you 2 messages',
          connectionId: 500,
          createdAt: nowIso,
        );
      await pumpAt(tester, backend, '/discover');
      expect(find.byTooltip(S.notificationsWithUnread(1)), findsOneWidget);

      await goTo(tester, '/profile');
      expect(find.text(S.unreadNotifications(1)), findsOneWidget);
      await tapVisible(tester, find.text(S.notifications));
      expect(find.byType(NotificationsScreen), findsOneWidget);

      expect(find.text(S.today), findsOneWidget);
      expect(find.text(S.earlier), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Sita sent you 2 messages')).dy,
        lessThan(tester.getTopLeft(find.text(S.earlier)).dy),
      );
      // Unread is said in words, not only by the pink dot.
      expect(
        find.bySemanticsLabel(RegExp('^${S.unreadLabel}. New message')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel(RegExp("^It's mutual!")), findsOneWidget);
    });

    testWidgets('a tap marks it read and opens the chat', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      backend.addNotification(id: 7, connectionId: 500, createdAt: nowIso);
      await pumpAt(tester, backend, '/notifications');
      await tapVisible(tester, find.text('Sita sent you a message'));
      expect(
        backend.api.calls('PATCH', '/me/notifications/7/read'),
        hasLength(1),
      );
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(backend.notifications.single['read'], isTrue);
    });

    testWidgets('Mark all read clears the dots and the button', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..addNotification(id: 1, createdAt: nowIso)
        ..addNotification(id: 2, createdAt: nowIso);
      await pumpAt(tester, backend, '/notifications');
      await tapVisible(tester, find.text(S.markAllRead));
      expect(
        backend.api.calls('POST', '/me/notifications/read-all'),
        hasLength(1),
      );
      expect(find.text(S.markAllRead), findsNothing);
      expect(find.bySemanticsLabel(RegExp('^${S.unreadLabel}')), findsNothing);
    });

    testWidgets('empty list explains what will show up', (tester) async {
      await pumpAt(
        tester,
        FakeBackend(profileComplete: true),
        '/notifications',
      );
      expect(find.text(S.noNotifications), findsOneWidget);
      expect(find.text(S.noNotificationsBody), findsOneWidget);
    });

    testWidgets('a live message reloads the list and the bell', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      await pumpAt(tester, backend, '/discover');
      final before = backend.api.calls('GET', '/me/notifications').length;
      backend.addNotification(id: 3, connectionId: 500, createdAt: nowIso);
      backend.receive(500, 'Hi!');
      await tester.pumpAndSettle();
      expect(
        backend.api.calls('GET', '/me/notifications').length,
        greaterThan(before),
      );
      expect(find.byTooltip(S.notificationsWithUnread(1)), findsOneWidget);
    });
  });

  group('bottom bar', () {
    testWidgets('four tabs and a pink "Plan to meet" that picks a connection', (
      tester,
    ) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'));
      await pumpAt(tester, backend, '/discover');
      final tabs = [
        S.tabDiscover,
        S.tabConnections,
        S.tabActivities,
        S.tabProfile,
      ];
      for (final (i, label) in tabs.indexed) {
        expect(
          find.bySemanticsLabel('$label, tab ${i + 1} of 4'),
          findsOneWidget,
          reason: label,
        );
      }

      await tapVisible(tester, find.byTooltip(S.planToMeet));
      expect(find.text(S.planWithWho), findsOneWidget);
      await tapVisible(tester, find.text('Sita'));
      expect(find.byType(PlanMeetupScreen), findsOneWidget);
    });

    testWidgets('without connections it points back to Discover', (
      tester,
    ) async {
      await pumpAt(tester, FakeBackend(profileComplete: true), '/profile');
      await tapVisible(tester, find.byTooltip(S.planToMeet));
      expect(find.text(S.noOneToPlan), findsOneWidget);
      await tapVisible(tester, find.text(S.keepDiscovering));
      expect(find.text(S.planWithWho), findsNothing);
      expect(find.byType(DiscoverScreen), findsOneWidget);
    });
  });
}
