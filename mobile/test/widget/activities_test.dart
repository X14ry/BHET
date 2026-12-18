import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/dev/dev_strings.dart';
import 'package:bhet/core/router/app_router.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/activities/data/repository/esewa_launcher.dart';
import 'package:bhet/features/activities/presentation/screens/activities_screen.dart';
import 'package:bhet/features/activities/presentation/screens/activity_detail_screen.dart';
import 'package:bhet/features/activities/presentation/screens/booking_confirmed_screen.dart';
import 'package:bhet/features/activities/presentation/screens/booking_detail_screen.dart';
import 'package:bhet/features/activities/presentation/screens/booking_flow_screen.dart';
import 'package:bhet/features/activities/presentation/screens/my_bookings_screen.dart';
import 'package:bhet/features/activities/presentation/screens/wallet_screen.dart';
import 'package:bhet/features/meetups/presentation/screens/plans_screen.dart';
import 'package:flutter/material.dart';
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
  // Tall enough for the calendar and the step buttons.
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(
    tester,
    api: backend.api,
    store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
  );
  await tester.pumpAndSettle();
  await goTo(tester, location);
}

Finder get continueButton => find.widgetWithText(FilledButton, S.continueLabel);

/// Activity step (consent) -> Time (first free session) -> Place -> Pay.
Future<void> walkToPay(WidgetTester tester, {bool hasPin = true}) async {
  expect(find.byType(BookingFlowScreen), findsOneWidget);
  await tapVisible(tester, continueButton); // consent missing
  expect(find.text(S.consentRequired), findsOneWidget);
  await tapVisible(tester, find.text(S.bookingConsent));
  await tapVisible(tester, continueButton);

  // Time: the first day with places is chosen; pick its time.
  expect(find.text(S.chooseDay), findsOneWidget);
  await tapVisible(tester, continueButton); // no time yet
  expect(find.text(S.chooseSessionFirst), findsWidgets);
  await tapVisible(tester, find.textContaining(S.spotsLeft(10)));
  await tapVisible(tester, continueButton);

  expect(find.text(S.meetingPoint), findsOneWidget);
  // A pin on the map when the place has coordinates, otherwise words.
  expect(
    find.byKey(const ValueKey('map:1')),
    hasPin ? findsOneWidget : findsNothing,
  );
  expect(find.text(S.mapUnavailable), hasPin ? findsNothing : findsOneWidget);
  await tapVisible(tester, continueButton);
  expect(find.text(S.summary), findsOneWidget);
}

void main() {
  testWidgets('the Activities tab lists, filters and switches to Bookings '
      'and Plans', (tester) async {
    final backend = FakeBackend(profileComplete: true);
    await pumpAt(tester, backend, '/discover');
    await tapVisible(tester, find.text(S.tabActivities));
    expect(find.byType(ActivitiesScreen), findsOneWidget);
    expect(find.text('Sunset trails'), findsOneWidget);
    expect(find.text('Heritage photo walk'), findsOneWidget);

    await tapVisible(tester, find.text('Culture'));
    expect(backend.api.calls('GET', '/activities').last.queryParameters, {
      'category': 'CULTURE',
    });
    expect(find.text('Sunset trails'), findsNothing);

    await tapVisible(tester, find.text(S.bookingsSegment));
    expect(find.byType(MyBookingsScreen), findsOneWidget);
    expect(find.text(S.noBookings), findsOneWidget);
    await tapVisible(tester, find.text(S.tabPlans));
    expect(find.byType(PlansScreen), findsOneWidget);
    await tapVisible(tester, find.text(S.exploreSegment));
    expect(find.byType(ActivitiesScreen), findsOneWidget);
  });

  testWidgets('a free activity: details, time, place, confirm, receipt, '
      'cancel', (tester) async {
    final backend = FakeBackend(profileComplete: true);
    await pumpAt(tester, backend, '/activities');
    await tapVisible(tester, find.text('Heritage photo walk'));
    expect(find.byType(ActivityDetailScreen), findsOneWidget);
    expect(find.text(S.nobodyYouKnow), findsOneWidget);
    await tapVisible(tester, find.text(S.joinForFree));

    await tester.enterText(
      find.widgetWithText(TextFormField, S.bookingNotes),
      'Bringing a film camera',
    );
    await walkToPay(tester, hasPin: false);
    // The summary names the place.
    expect(find.textContaining('Patan Durbar Square'), findsWidgets);
    await tapVisible(tester, find.text(S.confirmBooking));

    final body =
        backend.api.calls('POST', '/activities/2/bookings').single.data as Map;
    expect(body['method'], 'FREE');
    expect(body['attendeeName'], 'Asha');
    expect(body['notes'], 'Bringing a film camera');
    expect(body['consent'], isTrue);
    expect(find.byType(BookingConfirmedScreen), findsOneWidget);
    expect(find.text(S.bookingConfirmedTitle), findsWidgets);

    await tapVisible(tester, find.text(S.viewMyBooking));
    expect(find.byType(BookingDetailScreen), findsOneWidget);
    expect(find.text('BH-7K3P9Q'), findsOneWidget);
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, S.cancelBooking),
    );
    await tapVisible(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(S.cancelBooking),
      ),
    );
    expect(backend.bookings.single['status'], 'CANCELLED');
    expect(find.text(S.bookingCancelled), findsOneWidget);
  });

  testWidgets('a booking BHET cancelled says why, and that it was refunded', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true);
    await pumpAt(tester, backend, '/activities');
    await tapVisible(tester, find.text('Heritage photo walk'));
    await tapVisible(tester, find.text(S.joinForFree));
    await walkToPay(tester, hasPin: false);
    await tapVisible(tester, find.text(S.confirmBooking));

    // A moderator cancels the session; the person opens the booking later.
    backend.bookings.single
      ..['status'] = 'CANCELLED'
      ..['cancelledByBhet'] = true
      ..['cancelReason'] = 'The square is closed for a festival';
    await goTo(tester, '/activities');
    await goTo(tester, AppRoutes.booking(backend.bookings.single['id'] as int));
    expect(find.byType(BookingDetailScreen), findsOneWidget);
    expect(
      find.text(
        S.cancelledByBhet('The square is closed for a festival', paid: false),
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, S.cancelBooking), findsNothing);
  });

  testWidgets('a paid activity with eSewa: the server-signed form is opened, '
      'then verified', (tester) async {
    final backend = FakeBackend(profileComplete: true);
    await pumpAt(tester, backend, '/activity/1/book');
    await walkToPay(tester);
    // The wallet is empty, so only eSewa can be chosen.
    expect(find.text(S.walletTooLow, findRichText: true), findsNothing);
    expect(find.textContaining(S.walletTooLow), findsOneWidget);
    await tapVisible(tester, find.text(S.esewaTitle));
    expect(find.text(S.esewaTestMode), findsOneWidget);
    await tapVisible(tester, find.text(S.payWithEsewa));

    expect(backend.esewa.opened.single.fields['signature'], 'server-signed');
    final verify = backend.api.calls('POST', '/me/payments/800/verify').single;
    expect(verify.data, {'data': 'signed-by-esewa', 'outcome': 'success'});
    expect(find.byType(BookingConfirmedScreen), findsOneWidget);
    expect(backend.bookings.single['status'], 'CONFIRMED');
  });

  testWidgets('test mode: "Simulate payment" confirms the booking without '
      'eSewa', (tester) async {
    // eSewa itself never confirms (its sandbox is down), yet it is paid.
    final backend = FakeBackend(profileComplete: true)..esewaConfirms = false;
    backend.esewa.next = const EsewaReturn(EsewaOutcome.simulated);
    await pumpAt(tester, backend, '/activity/1/book');
    await walkToPay(tester);
    await tapVisible(tester, find.text(S.esewaTitle));
    await tapVisible(tester, find.text(S.payWithEsewa));

    expect(
      backend.api.calls('POST', '/me/payments/800/simulate'),
      hasLength(1),
    );
    expect(backend.api.calls('POST', '/me/payments/800/verify'), isEmpty);
    expect(find.byType(BookingConfirmedScreen), findsOneWidget);
    expect(backend.bookings.single['status'], 'CONFIRMED');
    expect(backend.payments[800]!['providerRef'], 'SIMULATED');
  });

  testWidgets('the eSewa test-mode bar offers "Simulate payment"', (
    tester,
  ) async {
    var simulated = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: EsewaTestModeBar(onSimulate: () => simulated++)),
      ),
    );
    expect(find.text(S.esewaTestMode), findsOneWidget);
    expect(find.text(DevStrings.esewaSimulateHint), findsOneWidget);
    await tester.tap(
      find.widgetWithText(OutlinedButton, DevStrings.esewaSimulate),
    );
    expect(simulated, 1);
  });

  testWidgets('without a simulate callback (prod builds) the bar only shows '
      'the test login', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: EsewaTestModeBar())),
    );
    expect(find.text(S.esewaTestMode), findsOneWidget);
    expect(find.text(DevStrings.esewaSimulate), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('an eSewa payment the payer gives up on says so and stays on '
      'Pay', (tester) async {
    final backend = FakeBackend(profileComplete: true)..esewaConfirms = false;
    backend.esewa.next = const EsewaReturn(EsewaOutcome.failure);
    await pumpAt(tester, backend, '/activity/1/book');
    await walkToPay(tester);
    await tapVisible(tester, find.text(S.esewaTitle));
    await tapVisible(tester, find.text(S.payWithEsewa));
    expect(backend.api.calls('POST', '/me/payments/800/verify').single.data, {
      'outcome': 'failure',
    });
    expect(find.text(S.paymentCancelled), findsOneWidget);
    expect(find.byType(BookingConfirmedScreen), findsNothing);
    expect(backend.bookings.single['status'], 'CANCELLED');
  });

  testWidgets('the wallet: top up through eSewa, then pay from it', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true);
    await pumpAt(tester, backend, '/wallet');
    expect(find.byType(WalletScreen), findsOneWidget);
    expect(find.text(S.rupees(0)), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(FilledButton, S.topUp));
    await tapVisible(tester, find.text(S.rupees(500)));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.payWithEsewa));
    expect(
      (backend.api.calls('POST', '/me/wallet/top-up').single.data
          as Map)['amountNpr'],
      500,
    );
    expect(find.text(S.topUpDone), findsOneWidget);
    expect(find.text(S.rupees(500)), findsWidgets);
    expect(find.text('Wallet top-up (eSewa)'), findsOneWidget);
    // Let the "topped up" message go before moving on.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await goTo(tester, '/activity/1/book');
    await walkToPay(tester);
    await tapVisible(tester, find.text(S.wallet));
    await tapVisible(tester, find.text(S.payAmount(300)));
    expect(
      (backend.api.calls('POST', '/activities/1/bookings').single.data
          as Map)['method'],
      'WALLET',
    );
    expect(backend.esewa.opened, hasLength(1)); // only the top-up
    expect(find.byType(BookingConfirmedScreen), findsOneWidget);
    expect(backend.walletBalance, 200);
  });

  testWidgets('"When I\'m free": pick a day part and save', (tester) async {
    final backend = FakeBackend(profileComplete: true);
    await pumpAt(tester, backend, '/activities');
    await tapVisible(tester, find.byTooltip(S.whenImFree));
    await tapVisible(tester, find.text('Evening'));
    await tapVisible(tester, find.text(S.saveAvailability));
    final slots =
        (backend.api.calls('PUT', '/me/availability').single.data
                as Map)['slots']
            as List;
    expect(slots.single, {
      'date': DateTime.now().toIso8601String().substring(0, 10),
      'part': 'EVENING',
    });
    expect(find.text(S.availabilitySaved), findsOneWidget);
  });

  testWidgets('Profile shows the wallet balance', (tester) async {
    final backend = FakeBackend(profileComplete: true)..walletBalance = 1200;
    await pumpAt(tester, backend, '/profile');
    expect(find.text(S.walletBalance(1200)), findsOneWidget);
    await tapVisible(tester, find.text(S.wallet));
    expect(find.byType(WalletScreen), findsOneWidget);
  });
}
