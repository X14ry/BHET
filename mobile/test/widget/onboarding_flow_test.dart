import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/auth/presentation/screens/register_screen.dart';
import 'package:bhet/features/onboarding/presentation/screens/under_age_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import '../helpers/fake_api.dart';
import '../helpers/test_app.dart';

/// Picks [date] in the Material date picker via its text-input mode.
Future<void> pickDate(WidgetTester tester, DateTime date) async {
  await tester.tap(find.text(S.chooseDateOfBirth).last);
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.edit_outlined));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byType(TextField).last,
    DateFormat.yMd('en_US').format(date),
  );
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('first launch: the welcome screen, its three promises, '
      'then the 18+ gate', (tester) async {
    final store = MemoryKeyValueStore();
    await pumpApp(tester, api: FakeApi(), store: store);
    await pumpUntilFound(tester, find.text(S.welcomeTitle));

    expect(find.bySemanticsLabel(S.welcomeTitleSpoken), findsOneWidget);
    expect(find.bySemanticsLabel(S.welcomeHero), findsOneWidget);
    expect(find.bySemanticsLabel(S.pageOf(1, 4)), findsOneWidget);
    // Swiping shows intent, location privacy and safety.
    for (final (page, title) in [
      (2, S.onboarding1Title),
      (3, S.onboarding2Title),
      (4, S.onboarding3Title),
    ]) {
      await tester.fling(find.byType(PageView), const Offset(-600, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(find.bySemanticsLabel(S.pageOf(page, 4)), findsOneWidget);
    }

    await tester.tap(find.widgetWithText(FilledButton, S.getStarted));
    await tester.pumpAndSettle();
    expect(find.text(S.ageGateTitle), findsOneWidget);
    expect(find.text(S.stepOf(1, 3)), findsOneWidget);
    expect(store.values['onboarding.seen'], 'true');
  });

  testWidgets('Log in on the welcome screen opens the login form', (
    tester,
  ) async {
    final store = MemoryKeyValueStore();
    await pumpApp(tester, api: FakeApi(), store: store);
    await pumpUntilFound(tester, find.text(S.welcomeTitle));
    await tester.tap(find.widgetWithText(OutlinedButton, S.logIn));
    await tester.pumpAndSettle();
    expect(find.text(S.logInTitle), findsOneWidget);
    expect(store.values['onboarding.seen'], 'true');
  });

  testWidgets('the age gate requires a date and stops under-18s', (
    tester,
  ) async {
    await pumpApp(
      tester,
      api: FakeApi(),
      store: MemoryKeyValueStore({'onboarding.seen': 'true'}),
    );
    await pumpUntilFound(tester, find.text(S.logInTitle));
    await tester.tap(find.text(S.noAccount));
    await tester.pumpAndSettle();

    await tester.tap(find.text(S.continueLabel));
    await tester.pump();
    expect(find.text(S.dobRequired), findsOneWidget);

    final now = DateTime.now();
    await pickDate(tester, DateTime(now.year - 15, 1, 15));
    expect(find.text(S.yourAge(15)), findsOneWidget);
    await tester.tap(find.text(S.continueLabel));
    await tester.pumpAndSettle();
    expect(find.byType(UnderAgeScreen), findsOneWidget);
    expect(find.text(S.createAccount), findsNothing); // no way forward
  });

  testWidgets('adults continue to registration with the date filled in', (
    tester,
  ) async {
    await pumpApp(
      tester,
      api: FakeApi(),
      store: MemoryKeyValueStore({'onboarding.seen': 'true'}),
    );
    await pumpUntilFound(tester, find.text(S.logInTitle));
    await tester.tap(find.text(S.noAccount));
    await tester.pumpAndSettle();
    await pickDate(tester, DateTime(2000, 5, 17));
    await tester.tap(find.text(S.continueLabel));
    await tester.pumpAndSettle();

    final register = tester.widget<RegisterScreen>(find.byType(RegisterScreen));
    expect(register.dateOfBirth, '2000-05-17');
    expect(find.text('May 17, 2000'), findsOneWidget);
  });
}
