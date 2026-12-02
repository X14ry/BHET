import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/widgets/state_views.dart';
import 'package:bhet/core/widgets/status_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_backend.dart';
import '../helpers/fake_platform.dart';
import '../helpers/test_app.dart';

void main() {
  // Each route at 200% text size on a small phone (320 x 640 dp): any
  // overflow would throw a layout error and fail the test.
  for (final route in [
    '/welcome',
    '/age-check',
    '/under-18',
    '/register?dob=2000-05-17',
    '/login',
    '/verify-email?email=asha@example.test',
    '/forgot-password',
    '/reset-password?email=asha@example.test',
  ]) {
    testWidgets('$route has no overflow at 200% text size', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpApp(
        tester,
        api: FakeApi(),
        store: MemoryKeyValueStore({'onboarding.seen': 'true'}),
        textScale: 2,
      );
      await pumpUntilFound(tester, find.byType(Scaffold));
      await goTo(tester, route);
      expect(tester.takeException(), isNull);
    });
  }

  group('signed-in screens at 200% text size on a small phone', () {
    Future<void> pumpSmall(WidgetTester tester, FakeBackend backend) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(
        tester,
        api: backend.api,
        store: MemoryKeyValueStore(
          signedInValues(profileComplete: backend.profileComplete),
        ),
        textScale: 2,
      );
      await tester.pumpAndSettle();
    }

    // Each setup step (setup opens at the first missing one).
    final steps = <String, FakeBackend Function()>{
      'about you': FakeBackend.new,
      'intention': () => FakeBackend()
        ..displayName = 'Asha'
        ..gender = 'WOMAN',
      'interests': () => FakeBackend()
        ..displayName = 'Asha'
        ..gender = 'WOMAN'
        ..intention = 'FRIENDS',
      'photos and area': () => FakeBackend()
        ..displayName = 'Asha'
        ..gender = 'WOMAN'
        ..intention = 'FRIENDS'
        ..interestIds = [1, 2, 3]
        ..photos.add({'id': 1, 'url': 'http://x/a.jpg', 'position': 1}),
    };
    for (final MapEntry(key: name, value: make) in steps.entries) {
      testWidgets('setup step: $name', (tester) async {
        await pumpSmall(tester, make());
        expect(find.text(S.setupTitle), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    FakeBackend full() {
      final backend = FakeBackend(profileComplete: true)
        ..bio = 'Weekend hiker and momo fan'
        ..cards.add(
          cardJson(
            7,
            'Bikash Shrestha Maharjan',
            intention: 'DATING',
            bio: 'Coffee, long walks and photography around Patan.',
            whyShown:
                'Also looking for dating. You both like Hiking and Tea. '
                'Also in Lalitpur.',
          ),
        );
      backend.addConnection(
        cardJson(7, 'Bikash Shrestha Maharjan'),
        lastMessage: {
          'id': 1,
          'body': 'Namaste! Are you free for tea on Saturday afternoon?',
          'senderId': 7,
          'createdAt': '2026-11-26T08:15:00.000Z',
        },
        unreadCount: 12,
      );
      // Phase 8: a long chat, an accepted plan, a blocked user.
      for (var i = 0; i < 6; i++) {
        backend.messages[500]!.add({
          'id': 10 + i,
          'connectionId': 500,
          'senderId': i.isEven ? 7 : FakeBackend.myId,
          'body':
              'Message $i: shall we meet at the museum cafe after the '
              'afternoon rain, around four?',
          'clientId': null,
          'createdAt': '2026-11-26T08:15:00.000Z',
          'readAt': '2026-11-26T08:20:00.000Z',
        });
      }
      backend
        ..otherProposes(
          500,
          status: 'ACCEPTED',
          note: 'I will wait by the main gate in a red jacket.',
        )
        ..blockedIds.add(9);
      // Phase 9: trusted contacts with long details.
      backend.trustedContacts.addAll([
        for (var i = 1; i <= 2; i++)
          {
            'id': i,
            'name': 'Trusted contact number $i with a long name',
            'phone': '+97798123456$i',
            'email': 'contact.number.$i@example.test',
          },
      ]);
      return backend;
    }

    for (final route in [
      '/discover',
      '/connections',
      '/connections/500',
      '/mutual/500',
      '/profile',
      '/profile/edit',
      '/profile/preferences',
      '/preferences?setup=1',
      '/connections/500/profile',
      '/plans',
      '/meetups/900',
      '/plan-meetup/500',
      '/safety',
      '/privacy',
      '/verification',
      '/notifications',
      '/activities',
      '/bookings',
      '/activity/1',
      '/activity/1/book',
      '/wallet',
      '/availability',
      '/blocked-users',
      // Phase 9
      '/profile/settings',
      '/trusted-contacts',
      '/notification-settings',
      '/export-data',
      '/delete-account',
      '/about',
      '/checkin/900',
      '/safety?meetup=900',
      // Redesign
      '/ready',
    ]) {
      testWidgets(route, (tester) async {
        await pumpSmall(tester, full());
        await goTo(tester, route);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('full profile from a card', (tester) async {
      await pumpSmall(tester, full());
      await tester.tap(find.text('Bikash Shrestha Maharjan, 24'));
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsOneWidget);
      await tester.scrollUntilVisible(
        find.bySemanticsLabel(S.likeLabel('Bikash Shrestha Maharjan')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    });
    testWidgets('chat with a failed message, the shield sheet, the report '
        'form', (tester) async {
      final backend = full()
        ..sendError = {
          'code': 'RATE_LIMITED',
          'message': 'You are sending messages too fast. Please slow down.',
        };
      await pumpSmall(tester, backend);
      await goTo(tester, '/connections/500');
      await tester.enterText(find.byType(TextField), 'Are you still coming?');
      await tester.pump();
      await tester.tap(find.byTooltip(S.send));
      await tester.pumpAndSettle();
      expect(find.text(S.retry), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip(S.safetyFor('Bikash Shrestha Maharjan')));
      await tester.pumpAndSettle();
      expect(find.text(S.unmatch), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text(S.report));
      await tester.tap(find.text(S.report));
      await tester.pumpAndSettle();
      expect(find.text(S.sendReport), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('chat, meetup and safety screens meet tap target and contrast '
      'guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    final backend = FakeBackend(profileComplete: true)
      ..addConnection(cardJson(8, 'Sita'));
    backend
      ..receive(500, 'Namaste!')
      ..otherProposes(500, status: 'ACCEPTED');
    await pumpApp(
      tester,
      api: backend.api,
      store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
    );
    await tester.pumpAndSettle();
    for (final route in [
      '/connections',
      '/connections/500',
      '/meetups/900',
      '/safety',
      '/privacy',
      '/verification',
      '/profile/settings',
      '/profile',
      '/notifications',
      '/activities',
      '/activity/1',
      '/activity/1/book',
      '/wallet',
      '/availability',
    ]) {
      await goTo(tester, route);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }
    await goTo(tester, '/connections/500');
    await tester.tap(find.byTooltip(S.safetyFor('Sita')));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  for (final dark in [false, true]) {
    testWidgets('settings screens meet tap target, label and contrast '
        'guidelines (${dark ? 'dark' : 'light'} theme)', (tester) async {
      final handle = tester.ensureSemantics();
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'))
        ..trustedContacts.add({
          'id': 1,
          'name': 'Didi',
          'phone': '+9779812345678',
          'email': null,
        });
      backend.otherProposes(
        500,
        status: 'ACCEPTED',
        at: DateTime.now().subtract(const Duration(hours: 2)),
      );
      await pumpApp(
        tester,
        api: backend.api,
        store: MemoryKeyValueStore({
          ...signedInValues(profileComplete: true),
          'settings.theme_mode': dark ? 'dark' : 'light',
        }),
        platform: TestPlatform(notifier: FakeLocalNotifier(allowed: false)),
      );
      await tester.pumpAndSettle();
      for (final route in [
        '/profile/settings',
        '/trusted-contacts',
        '/notification-settings',
        '/export-data',
        '/delete-account',
        '/about',
        '/checkin/900',
        '/safety?meetup=900',
        '/plans',
      ]) {
        await goTo(tester, route);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
      handle.dispose();
    });
  }

  testWidgets('the offline banner is announced and readable', (tester) async {
    final handle = tester.ensureSemantics();
    final platform = TestPlatform(
      connectivity: FakeConnectivity(online: false),
    );
    await pumpApp(
      tester,
      api: FakeBackend(profileComplete: true).api,
      store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
      platform: platform,
      textScale: 2,
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(S.offlineBanner), findsOneWidget);
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('discover and setup meet tap target and contrast guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final backend = FakeBackend(profileComplete: true)
      ..cards.add(cardJson(7, 'Bikash', bio: 'Coffee and long walks'));
    await pumpApp(
      tester,
      api: backend.api,
      store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bikash, 24'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));

    await goTo(tester, '/profile/edit');
    expect(find.text(S.stepOf(1, 4)), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('tap targets are at least 48 x 48 dp and meet text contrast', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      api: FakeApi(),
      store: MemoryKeyValueStore({'onboarding.seen': 'true'}),
    );
    await pumpUntilFound(tester, find.text(S.logInTitle));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('status and error states use text + icon, not colour alone', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const StatusBanner(
                kind: StatusKind.error,
                message: 'Could not save',
              ),
              SizedBox(
                height: 200,
                child: ErrorView(
                  message: 'Offline',
                  isConnectivity: true,
                  onRetry: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Error: Could not save'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(find.text('No connection'), findsOneWidget);
    expect(find.text(S.tryAgain), findsOneWidget);
  });
}
