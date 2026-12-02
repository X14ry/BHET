import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/verification/presentation/screens/verification_screen.dart';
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
  await pumpApp(
    tester,
    api: backend.api,
    store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
  );
  await tester.pumpAndSettle();
  await goTo(tester, location);
}

Finder startButton(String step) =>
    find.bySemanticsLabel('${S.stepStart}: $step');

FilledButton submitButton(WidgetTester tester) => tester.widget<FilledButton>(
  find.widgetWithText(FilledButton, S.submitForReview),
);

void main() {
  testWidgets('demo verification: both steps, then submit makes it pending', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true);
    await pumpAt(tester, backend, '/verification');
    expect(find.byType(VerificationScreen), findsOneWidget);
    // Always labelled as a demo.
    expect(find.text(S.verificationDemo), findsOneWidget);
    expect(find.text(S.verificationNotVerified), findsOneWidget);
    expect(submitButton(tester).onPressed, isNull);

    // A step asks first; Cancel changes nothing.
    await tapVisible(tester, startButton(S.stepSelfie));
    expect(find.text(S.stepConfirmBody), findsOneWidget);
    await tapVisible(tester, find.text(S.cancel));
    expect(backend.api.calls('POST', '/me/verification/steps/selfie'), isEmpty);

    await tapVisible(tester, startButton(S.stepSelfie));
    await tapVisible(tester, find.text(S.markDone));
    expect(
      backend.api.calls('POST', '/me/verification/steps/selfie'),
      hasLength(1),
    );
    expect(startButton(S.stepSelfie), findsNothing);
    expect(find.text(S.stepDone), findsOneWidget);
    expect(submitButton(tester).onPressed, isNull); // one step left

    await tapVisible(tester, startButton(S.stepIdDocument));
    await tapVisible(tester, find.text(S.markDone));
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, S.submitForReview),
    );
    expect(backend.verification['status'], 'PENDING');
    expect(find.text(S.verificationSubmitted), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget); // the status badge
    expect(find.text(S.verificationPendingBody), findsOneWidget);
    // Locked while it is reviewed: no Start buttons, no Submit.
    expect(startButton(S.stepSelfie), findsNothing);
    expect(find.text(S.submitForReview), findsNothing);
  });

  testWidgets('a rejection explains itself and the steps can be redone', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true)
      ..verification['status'] = 'REJECTED';
    await pumpAt(tester, backend, '/verification');
    expect(find.text(S.verificationRejected), findsOneWidget);
    expect(find.text(S.verificationRejectedBody), findsOneWidget);
    expect(startButton(S.stepSelfie), findsOneWidget);
  });

  testWidgets('a verified profile has nothing left to do', (tester) async {
    final backend = FakeBackend(profileComplete: true)
      ..verification.addAll({
        'status': 'VERIFIED',
        'selfieDoneAt': '2026-12-01T09:00:00.000Z',
        'idDocumentDoneAt': '2026-12-01T09:00:00.000Z',
      });
    await pumpAt(tester, backend, '/verification');
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text(S.verificationVerifiedBody), findsOneWidget);
    expect(find.text(S.stepDone), findsNWidgets(2));
    expect(find.text(S.submitForReview), findsNothing);
  });

  testWidgets('the Safety center links to it with the current status', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true)
      ..verification['status'] = 'PENDING';
    await pumpAt(tester, backend, '/safety');
    expect(find.text(S.needHelpNow), findsOneWidget);
    expect(find.text(S.verificationPending), findsOneWidget);
    await tapVisible(tester, find.text(S.identityVerification));
    expect(find.byType(VerificationScreen), findsOneWidget);
  });
}
