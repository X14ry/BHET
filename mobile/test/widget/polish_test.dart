import 'package:bhet/app.dart';
import 'package:bhet/core/router/app_router.dart';
import 'package:bhet/features/activities/presentation/screens/booking_confirmed_screen.dart';
import 'package:bhet/features/onboarding/presentation/screens/ready_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/theme/app_theme.dart';
import 'package:bhet/core/theme/transitions.dart';
import 'package:bhet/core/widgets/photo_hero.dart';
import 'package:bhet/features/activities/presentation/screens/activity_detail_screen.dart';
import 'package:bhet/features/chat/presentation/screens/chat_screen.dart';
import 'package:bhet/features/connections/presentation/screens/connection_detail_screen.dart';
import 'package:bhet/features/connections/presentation/screens/mutual_screen.dart';
import 'package:bhet/features/discovery/presentation/screens/profile_detail_screen.dart';
import 'package:bhet/features/notifications/presentation/widgets/notification_bell.dart';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Records the haptic feedback the app asks the phone for.
List<String> recordHaptics(WidgetTester tester) {
  final haptics = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add(call.arguments as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return haptics;
}

/// Hero tags of the heroes inside widgets of [type].
Set<Object> heroTagsIn(Type type) => {
  for (final element
      in find
          .descendant(of: find.byType(type), matching: find.byType(Hero))
          .evaluate())
    (element.widget as Hero).tag,
};

/// A confirmed booking (id 700) of the free "Heritage photo walk".
Future<void> seedBooking(FakeBackend backend) async {
  final detail = await backend.api.fetch(
    RequestOptions(
      method: 'POST',
      path: '/activities/2/bookings',
      data: {
        'method': 'FREE',
        'startsAt': DateTime.now()
            .add(const Duration(days: 3))
            .toUtc()
            .toIso8601String(),
        'attendeeName': 'Asha',
        'contactPhone': '+9779812345678',
        'notes': 'Bringing a film camera',
        'consent': true,
      },
    ),
    null,
    null,
  );
  expect(detail.statusCode, 201);
}

/// The scale of the page transition around [screen].
double scaleAbove(Type screen) => find
    .ancestor(of: find.byType(screen), matching: find.byType(ScaleTransition))
    .evaluate()
    .map((e) => (e.widget as ScaleTransition).scale.value)
    .first;

GoRouter router(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(BhetApp)))
        .read(routerProvider);

FakeBackend richBackend() {
  final backend = FakeBackend(profileComplete: true)
    ..bio = 'Weekend hiker and momo fan'
    ..cards.add(
      cardJson(
        7,
        'Bikash Shrestha Maharjan',
        intention: 'DATING',
        bio: 'Coffee, long walks and photography around Patan.',
      ),
    )
    ..addConnection(cardJson(8, 'Sita'))
    ..walletBalance = 1500;
  backend
    ..receive(500, 'Namaste! Tea on Saturday?')
    ..otherProposes(500, status: 'ACCEPTED');
  return backend;
}

void main() {
  group('haptics', () {
    testWidgets('a like is a medium tap, a pass a light click, and a match '
        'a heavy one', (tester) async {
      final haptics = recordHaptics(tester);
      final backend = FakeBackend(profileComplete: true)
        ..cards.addAll([
          cardJson(7, 'Bikash'),
          cardJson(8, 'Sita'),
          cardJson(9, 'Mina'),
        ])
        ..likedMe.add(9);
      await pumpApp(
        tester,
        api: backend.api,
        store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
      );
      await tester.pumpAndSettle();

      await tapVisible(tester, find.bySemanticsLabel(S.likeLabel('Bikash')));
      expect(haptics, ['HapticFeedbackType.mediumImpact']);

      haptics.clear();
      await tapVisible(tester, find.bySemanticsLabel(S.passLabel('Sita')));
      expect(haptics, ['HapticFeedbackType.selectionClick']);

      haptics.clear();
      await tapVisible(tester, find.bySemanticsLabel(S.likeLabel('Mina')));
      expect(haptics, [
        'HapticFeedbackType.mediumImpact',
        'HapticFeedbackType.heavyImpact',
      ]);
    });
  });

  group('hero photos', () {
    testWidgets('the discover card photo flies into the full profile', (
      tester,
    ) async {
      await pumpApp(
        tester,
        api: richBackend().api,
        store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
      );
      await tester.pumpAndSettle();
      final tag = HeroTags.discoverPhoto(7);
      expect(
        find.byWidgetPredicate((w) => w is Hero && w.tag == tag),
        findsOneWidget,
      );

      await tester.tap(find.text('Bikash Shrestha Maharjan, 24'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      // Mid-flight: the photo is drawn in the overlay, between the routes.
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(heroTagsIn(ProfileDetailScreen), {tag});

      // And back.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('chats row -> chat bar -> their profile share one photo', (
      tester,
    ) async {
      await pumpApp(
        tester,
        api: richBackend().api,
        store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
      );
      await tester.pumpAndSettle();
      await goTo(tester, '/connections');
      final tag = HeroTags.chatPhoto(500);
      expect(
        find.byWidgetPredicate((w) => w is Hero && w.tag == tag),
        findsOneWidget,
      );

      await tester.tap(find.textContaining('Sita').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(heroTagsIn(ChatScreen), contains(tag));

      await tester.tap(find.bySemanticsLabel('${S.viewProfile}: Sita'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(heroTagsIn(ConnectionDetailScreen), {tag});
    });

    testWidgets('an activity picture flies into the activity, across the '
        'tab and the full-screen page', (tester) async {
      await pumpApp(
        tester,
        api: richBackend().api,
        store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
      );
      await tester.pumpAndSettle();
      await goTo(tester, '/activities');
      await tester.tap(find.text('Heritage photo walk'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(heroTagsIn(ActivityDetailScreen), {HeroTags.activityArt(2)});
    });

    testWidgets('with animations turned off nothing flies', (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: PhotoHero(tag: 'x', child: SizedBox()),
          ),
        ),
      );
      final mode = tester.widget<HeroMode>(find.byType(HeroMode));
      expect(mode.enabled, isFalse);
    });
  });

  group('page transitions', () {
    test('Android slides and fades; iOS keeps the native swipe-back', () {
      final builders = AppTheme.light().pageTransitionsTheme.builders;
      expect(
        builders[TargetPlatform.android],
        isA<BhetPageTransitionsBuilder>(),
      );
      expect(
        builders[TargetPlatform.iOS],
        isA<CupertinoPageTransitionsBuilder>(),
      );
      expect(
        AppTheme.dark().pageTransitionsTheme.builders[TargetPlatform.android],
        isA<BhetPageTransitionsBuilder>(),
      );
    });

    testWidgets('a new screen fades in while it slides', (tester) async {
      await pumpApp(
        tester,
        api: richBackend().api,
        store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NotificationBell));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final fades = tester
          .widgetList<FadeTransition>(find.byType(FadeTransition))
          .map((f) => f.opacity.value)
          .where((v) => v > 0 && v < 1);
      expect(fades, isNotEmpty);
      await tester.pumpAndSettle();
    });

    testWidgets('with animations turned off the screen changes at once', (
      tester,
    ) async {
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: AppTheme.light(),
            navigatorKey: key,
            home: const Text('first'),
          ),
        ),
      );
      key.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Text('second')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      final fades = tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.text('second'),
              matching: find.byType(FadeTransition),
            ),
          )
          .where((f) => f.opacity.value < 1);
      expect(fades, isEmpty);
      await tester.pumpAndSettle();
    });

    testWidgets('"It\'s mutual", "You\'re ready" and "Booking confirmed" '
        'fade and grow in', (tester) async {
      final backend = FakeBackend(profileComplete: true)
        ..cards.add(cardJson(9, 'Mina'))
        ..likedMe.add(9);
      await pumpApp(
        tester,
        api: backend.api,
        store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(S.likeLabel('Mina')));
      // The swipe animation and the request, then the page starts.
      await pumpUntilFound(tester, find.byType(MutualScreen));
      await tester.pump(const Duration(milliseconds: 60));
      expect(scaleAbove(MutualScreen), inInclusiveRange(0.94, 0.999));
      await tester.pumpAndSettle();
      expect(find.text(S.mutualBody('Mina')), findsOneWidget);

      await seedBooking(backend);
      for (final (route, screen) in [
        ('/ready', ReadyScreen),
        ('/booking/700/confirmed', BookingConfirmedScreen),
      ]) {
        router(tester).go(route);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          scaleAbove(screen),
          inInclusiveRange(0.94, 0.999),
          reason: route,
        );
        await tester.pumpAndSettle();
        expect(scaleAbove(screen), 1);
      }
    });
  });

  group('dark theme', () {
    // Every signed-in screen in the dark theme: readable text (4.5:1),
    // labelled buttons, 48 dp targets.
    testWidgets('signed-in screens meet contrast, label and tap-target '
        'guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      final backend = richBackend();
      await seedBooking(backend);
      await pumpApp(
        tester,
        api: backend.api,
        store: MemoryKeyValueStore({
          ...signedInValues(profileComplete: true),
          'settings.theme_mode': 'dark',
        }),
      );
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
        Brightness.dark,
      );
      for (final route in [
        '/discover',
        '/discover/profile',
        '/connections',
        '/connections/500',
        '/connections/500/profile',
        '/mutual/500',
        '/profile',
        '/profile/edit',
        '/profile/preferences',
        '/notifications',
        '/activities',
        '/bookings',
        '/activity/1',
        '/activity/1/book',
        '/booking/700',
        '/booking/700/confirmed',
        '/wallet',
        '/availability',
        '/meetups/900',
        '/plan-meetup/500',
        '/safety',
        '/privacy',
        '/verification',
        '/ready',
      ]) {
        await goTo(tester, route);
        expect(tester.takeException(), isNull, reason: route);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      }
      handle.dispose();
    });

    testWidgets('signed-out screens meet the contrast guideline', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpApp(
        tester,
        api: FakeBackend().api,
        store: MemoryKeyValueStore({
          'onboarding.seen': 'true',
          'settings.theme_mode': 'dark',
        }),
      );
      await tester.pumpAndSettle();
      for (final route in [
        '/login',
        '/age-check',
        '/register?dob=2000-05-17',
        '/forgot-password',
      ]) {
        await goTo(tester, route);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      }
      handle.dispose();
    });
  });

  // The small phone (320 x 640) is covered route by route in
  // accessibility_test.dart; these are the Definition of Done sizes.
  for (final (name, size) in [
    ('360 x 640', const Size(360, 640)),
    ('412 x 915', const Size(412, 915)),
  ]) {
    testWidgets('no overflow at 200% text size on a $name phone', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final backend = richBackend();
      await seedBooking(backend);
      await pumpApp(
        tester,
        api: backend.api,
        store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
        textScale: 2,
      );
      await tester.pumpAndSettle();
      for (final route in [
        '/discover',
        '/discover/profile',
        '/connections',
        '/connections/500',
        '/connections/500/profile',
        '/mutual/500',
        '/profile',
        '/notifications',
        '/activities',
        '/bookings',
        '/activity/1',
        '/activity/1/book',
        '/booking/700',
        '/booking/700/confirmed',
        '/wallet',
        '/availability',
        '/safety',
        '/privacy',
        '/verification',
        '/ready',
      ]) {
        await goTo(tester, route);
        expect(tester.takeException(), isNull, reason: route);
      }
    });
  }
}
