// Renders every screen of the Figma redesign to mobile/docs/screens/*.png
// (the screenshot checklist in the README links to them):
//
//   cd mobile
//   flutter test tool/screenshots/screens_test.dart
//
// It runs the real app with the fake backend from test/helpers, real fonts
// (Plus Jakarta Sans and Material Icons) and a 390 x 844 dp phone at 2x.
// Not part of `flutter test` (which only runs test/).
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bhet/app.dart';
import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/router/app_router.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/safety/data/models/safety_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/helpers/fake_api.dart';
import '../../test/helpers/fake_backend.dart';
import '../../test/helpers/test_app.dart';

const _outDir = 'docs/screens';

Future<void> _loadFonts() async {
  final jakarta = FontLoader('PlusJakartaSans');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    jakarta.addFont(
      rootBundle.load('assets/fonts/PlusJakartaSans-$weight.ttf'),
    );
  }
  await jakarta.load();
  final root = Platform.environment['FLUTTER_ROOT']!;
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ).readAsBytesSync();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(Future.value(ByteData.sublistView(icons)))).load();
}

/// A soft gradient with a person icon instead of a grey box, so photo
/// areas read as photos in the screenshots.
Widget _photo(BuildContext context, String url, BoxFit fit) {
  final hue = (url.hashCode % 360).abs().toDouble();
  return DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          HSLColor.fromAHSL(1, hue, 0.45, 0.72).toColor(),
          HSLColor.fromAHSL(1, (hue + 40) % 360, 0.5, 0.45).toColor(),
        ],
      ),
    ),
    child: const FittedBox(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Icon(Icons.person_rounded, color: Colors.white70),
      ),
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  FakeBackend backend,
  Map<String, String> store,
) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      // A new scope (and so a new backend) for every pump in one test.
      key: UniqueKey(),
      overrides: testOverrides(
        backend.api,
        MemoryKeyValueStore(store),
        null,
        null,
        null,
        _photo,
      ),
      retry: (retryCount, error) => null,
      child: const BhetApp(),
    ),
  );
  await tester.pump();
}

Future<void> _shot(
  WidgetTester tester,
  String name, {
  bool settle = true,
}) async {
  if (settle) await tester.pumpAndSettle();
  final element = find.byType(BhetApp).evaluate().single;
  await tester.runAsync(() async {
    final image = await captureImage(element);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_outDir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

Future<void> _go(WidgetTester tester, String location, {Object? extra}) async {
  final router = ProviderScope.containerOf(tester.element(find.byType(BhetApp)))
      .read(routerProvider);
  if (extra == null) {
    router.go(location);
  } else {
    router.push(location, extra: extra);
  }
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// [cardJson] with two photos.
Map<String, dynamic> _withPhotos(Map<String, dynamic> card) =>
    card
      ..['photos'] = [
        for (var i = 1; i <= 2; i++)
          {
            'id': card['userId'] * 10 + i,
            'url': 'http://x/${card['userId']}-$i.jpg',
            'position': i,
          },
      ];

String _ago(Duration d) => DateTime.now().subtract(d).toUtc().toIso8601String();

FakeBackend _rich() {
  final backend = FakeBackend(profileComplete: true)
    ..displayName = 'Asha'
    ..bio = 'Weekend hiker, momo hunter and amateur photographer.'
    ..photos.add({'id': 1, 'url': 'http://x/asha.jpg', 'position': 1})
    ..cards.addAll([
      _withPhotos(
        cardJson(
          7,
          'Maya Chen',
          intention: 'FRIENDS',
          bio: 'New in Lalitpur. Coffee, long walks and photography.',
          whyShown: 'You both like Hiking and Photography. Also in Lalitpur.',
        ),
      ),
      _withPhotos(cardJson(8, 'Sita')),
    ])
    ..walletBalance = 2450
    ..addConnection(
      _withPhotos(cardJson(7, 'Maya Chen')),
      lastMessage: {
        'id': 1,
        'body': 'See you at the trailhead!',
        'senderId': 7,
        'createdAt': DateTime.now()
            .subtract(const Duration(minutes: 12))
            .toUtc()
            .toIso8601String(),
      },
      unreadCount: 2,
    )
    ..addConnection(_withPhotos(cardJson(9, 'Bikash')))
    ..walletEntries.addAll([
      {
        'id': 2,
        'type': 'PAYMENT',
        'amountNpr': -300,
        'description': 'Sunset trails',
        'createdAt': _ago(const Duration(days: 1)),
      },
      {
        'id': 1,
        'type': 'TOP_UP',
        'amountNpr': 2750,
        'description': 'Wallet top-up (eSewa)',
        'createdAt': _ago(const Duration(days: 3)),
      },
    ]);
  backend
    ..addNotification(
      id: 3,
      title: 'New message',
      body: 'Maya Chen sent you 2 messages',
      connectionId: 500,
      createdAt: _ago(const Duration(minutes: 12)),
    )
    ..addNotification(
      id: 2,
      type: 'MEETUP',
      title: 'Plan accepted',
      body: 'Maya Chen accepted your plan',
      connectionId: 500,
      meetupId: 900,
      createdAt: _ago(const Duration(hours: 3)),
    )
    ..addNotification(
      id: 1,
      type: 'NEW_CONNECTION',
      title: "It's mutual!",
      body: 'You and Bikash are now connected',
      connectionId: 501,
      read: true,
      createdAt: _ago(const Duration(days: 2)),
    );
  backend
    ..receive(500, 'Hi! Are you joining Sunset trails on Saturday?')
    ..otherProposes(500, status: 'ACCEPTED');
  return backend;
}

Future<void> _book(FakeBackend backend) async {
  await backend.api.fetch(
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
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('entry and onboarding', (tester) async {
    final backend = FakeBackend();
    await _pump(tester, backend, {});
    await _shot(tester, '01-splash', settle: false);
    await _shot(tester, '02-welcome');
    await _go(tester, '/register?dob=2000-05-17');
    await _shot(tester, '03-create-account');
  });

  testWidgets('profile setup', (tester) async {
    final about = FakeBackend();
    await _pump(tester, about, signedInValues());
    await _shot(tester, '04-tell-us-about-you');

    final interests = FakeBackend()
      ..displayName = 'Asha'
      ..gender = 'WOMAN'
      ..intention = 'FRIENDS';
    await _pump(tester, interests, signedInValues());
    await _shot(tester, '05-what-are-you-into');

    await _pump(tester, _rich(), signedInValues(profileComplete: true));
    await _go(tester, '/ready');
    await _shot(tester, '06-youre-ready');
  });

  testWidgets('discovery', (tester) async {
    final backend = _rich();
    await _pump(tester, backend, signedInValues(profileComplete: true));
    await _shot(tester, '07-discover');
    await _tap(tester, find.text('Maya Chen, 24'));
    await _shot(tester, '08-profile-detail');
    await _go(tester, '/profile/preferences');
    await _shot(tester, '09-match-filters');
    await _go(tester, '/mutual/500');
    await _shot(tester, '10-go-together');

    final empty = FakeBackend(profileComplete: true);
    await _pump(tester, empty, signedInValues(profileComplete: true));
    await _shot(tester, '11-no-one-nearby');

    // The feed never answers: the skeleton stays.
    final loading = FakeBackend(profileComplete: true);
    loading.api.on(
      'GET',
      '/discovery',
      (_) => Completer<FakeResponse>().future,
    );
    await _pump(tester, loading, signedInValues(profileComplete: true));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await _shot(tester, '12-discovery-loading', settle: false);
  });

  testWidgets('activities and booking', (tester) async {
    final backend = _rich();
    await _book(backend);
    await _pump(tester, backend, signedInValues(profileComplete: true));
    await _go(tester, '/activities');
    await _shot(tester, '13-activities');
    await _go(tester, '/activity/1');
    await _shot(tester, '14-activity-detail');
    await _go(tester, '/activity/1/book');
    await _shot(tester, '15-enrollment-form');
    await _tap(tester, find.text(S.bookingConsent));
    await _tap(tester, find.widgetWithText(FilledButton, S.continueLabel));
    await _tap(tester, find.textContaining(S.spotsLeft(10)).first);
    await _shot(tester, '16-booking-time');
    await _tap(tester, find.widgetWithText(FilledButton, S.continueLabel));
    await _shot(tester, '17-booking-place');
    await _tap(tester, find.widgetWithText(FilledButton, S.continueLabel));
    await _shot(tester, '18-booking-pay');
    await _go(tester, '/availability');
    await _shot(tester, '19-availability');
    await _go(tester, '/booking/700/confirmed');
    await _shot(tester, '20-booking-confirmed');
    await _go(tester, '/booking/700');
    await _shot(tester, '21-booking-details-receipt');
    await _go(tester, '/wallet');
    await _shot(tester, '22-wallet');
  });

  testWidgets('messaging, safety and account', (tester) async {
    final backend = _rich();
    await _pump(tester, backend, signedInValues(profileComplete: true));
    await _go(tester, '/connections');
    await _shot(tester, '23-chats');
    await _go(tester, '/connections/500');
    await _shot(tester, '24-chat');
    await _go(
      tester,
      AppRoutes.report,
      extra: const SafetyTarget(
        userId: 7,
        displayName: 'Maya Chen',
        connectionId: 500,
      ),
    );
    await _shot(tester, '25-report-user');
    await _go(tester, '/safety');
    await _shot(tester, '26-safety-center');
    await _go(tester, '/verification');
    await _shot(tester, '27-identity-verification');
    await _go(tester, '/privacy');
    await _shot(tester, '28-privacy-security');
    await _go(tester, '/profile');
    await _shot(tester, '29-your-profile');
    await _go(tester, '/notifications');
    await _shot(tester, '30-notifications');
  });

  testWidgets('dark theme', (tester) async {
    final backend = _rich();
    await _pump(tester, backend, {
      ...signedInValues(profileComplete: true),
      'settings.theme_mode': 'dark',
    });
    await _shot(tester, 'dark-discover');
    await _go(tester, '/connections/500');
    await _shot(tester, 'dark-chat');
    await _go(tester, '/activity/1');
    await _shot(tester, 'dark-activity-detail');
    await _go(tester, '/wallet');
    await _shot(tester, 'dark-wallet');
  });
}
