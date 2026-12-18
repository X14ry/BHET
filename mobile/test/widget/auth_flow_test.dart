import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/dev/dev_strings.dart';
import 'package:bhet/core/network/session_events.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/auth/presentation/screens/login_screen.dart';
import 'package:bhet/features/auth/presentation/screens/verify_email_screen.dart';
import 'package:bhet/features/discovery/presentation/screens/discover_screen.dart';
import 'package:bhet/features/profile/presentation/screens/profile_setup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

Finder field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  testWidgets(
    'register -> verify with the development code -> log in -> profile setup',
    (tester) async {
      final api = FakeBackend().api
        ..on(
          'POST',
          '/auth/register',
          (_) => FakeResponse.data({
            'user': userJson(verified: false),
            'devOtp': '482913',
          }, status: 201),
        )
        ..on('POST', '/auth/verify-email', (request) {
          final body = request.data as Map;
          return body['otp'] == '482913'
              ? FakeResponse.data({'emailVerified': true})
              : FakeResponse.error(
                  400,
                  'INVALID_OTP',
                  'The code is incorrect or has expired',
                );
        })
        ..on('POST', '/auth/login', (_) => FakeResponse.data(sessionJson()));
      await pumpApp(
        tester,
        api: api,
        store: MemoryKeyValueStore({'onboarding.seen': 'true'}),
      );
      await pumpUntilFound(tester, find.text(S.logInTitle));

      // Straight to the form with a date of birth (the age gate has its own tests)
      await goTo(tester, '/register?dob=2000-05-17');

      await tester.enterText(field(S.yourName), 'Asha');
      await tester.enterText(field(S.email), 'asha@example.test');
      await tester.enterText(field(S.password), 'Sunrise2026');
      await tester.enterText(field(S.confirmPassword), 'Sunrise2026');
      await tester.ensureVisible(find.text(S.agreeGuidelines));
      await tester.tap(find.text(S.agreeGuidelines));
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, S.createAccount),
      );
      await tester.tap(find.widgetWithText(FilledButton, S.createAccount));
      await pumpUntilFound(tester, find.byType(VerifyEmailScreen));

      expect(find.text(DevStrings.devOtp('482913')), findsOneWidget);
      await tester.enterText(field(S.code), '000000');
      await tester.tap(find.widgetWithText(FilledButton, S.verify));
      await pumpUntilFound(
        tester,
        find.text('The code is incorrect or has expired'),
      );

      await tester.enterText(field(S.code), '482913');
      await tester.tap(find.widgetWithText(FilledButton, S.verify));
      await pumpUntilFound(tester, find.text(S.emailVerified));
      // Let the page transition finish (both screens have an email field).
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.widget<TextFormField>(field(S.email)).controller!.text,
        'asha@example.test',
      );

      await tester.enterText(field(S.password), 'Sunrise2026');
      await tester.tap(find.widgetWithText(FilledButton, S.logIn));
      // A new account has no profile yet: setup starts at step 1.
      await pumpUntilFound(tester, find.byType(ProfileSetupScreen));
      await pumpUntilFound(tester, find.text(S.stepOf(1, 4)));
      expect(find.text(S.stepBasics), findsOneWidget);
      await pumpUntilFound(tester, find.text(S.displayName));
      // The name typed at sign-up is already filled in.
      expect(
        tester.widget<TextFormField>(field(S.displayName)).controller!.text,
        'Asha',
      );
    },
  );

  testWidgets('sign-up needs a name and the community guidelines', (
    tester,
  ) async {
    final api = FakeBackend().api;
    await pumpApp(
      tester,
      api: api,
      store: MemoryKeyValueStore({'onboarding.seen': 'true'}),
    );
    await pumpUntilFound(tester, find.text(S.logInTitle));
    await goTo(tester, '/register?dob=2000-05-17');

    await tester.enterText(field(S.email), 'asha@example.test');
    await tester.enterText(field(S.password), 'Sunrise2026');
    await tester.enterText(field(S.confirmPassword), 'Sunrise2026');
    final create = find.widgetWithText(FilledButton, S.createAccount);
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.text(S.displayNameRequired), findsOneWidget);
    expect(find.text(S.agreeGuidelinesRequired), findsOneWidget);
    expect(api.calls('POST', '/auth/register'), isEmpty);

    // The guidelines can be read before agreeing.
    await tester.ensureVisible(find.text(S.readGuidelines));
    await tester.tap(find.text(S.readGuidelines));
    await tester.pumpAndSettle();
    expect(find.text(S.guidelinesTitle), findsOneWidget);
    expect(find.text(S.guidelines.first.$1), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, S.close));
    await tester.pumpAndSettle();
    expect(find.text(S.guidelinesTitle), findsNothing);
  });

  testWidgets('login validates locally, then shows server errors', (
    tester,
  ) async {
    final api = FakeApi()
      ..on(
        'POST',
        '/auth/login',
        (_) => FakeResponse.error(
          401,
          'INVALID_CREDENTIALS',
          'Email or password is incorrect',
        ),
      );
    await pumpApp(
      tester,
      api: api,
      store: MemoryKeyValueStore({'onboarding.seen': 'true'}),
    );
    await pumpUntilFound(tester, find.byType(LoginScreen));

    await tester.tap(find.widgetWithText(FilledButton, S.logIn));
    await tester.pump();
    expect(find.text(S.emailRequired), findsOneWidget);
    expect(find.text(S.passwordRequired), findsOneWidget);
    expect(api.requests, isEmpty);

    await tester.enterText(field(S.email), 'asha@example.test');
    await tester.enterText(field(S.password), 'Wrong12345');
    await tester.tap(find.widgetWithText(FilledButton, S.logIn));
    await pumpUntilFound(tester, find.text('Email or password is incorrect'));
    expect(
      find.bySemanticsLabel('Error: Email or password is incorrect'),
      findsOneWidget,
    );
  });

  testWidgets(
    'an unverified account is sent to the verify screen with a fresh code',
    (tester) async {
      final api = FakeApi()
        ..on(
          'POST',
          '/auth/login',
          (_) => FakeResponse.error(
            403,
            'EMAIL_NOT_VERIFIED',
            'Please verify your email',
          ),
        )
        ..on(
          'POST',
          '/auth/resend-otp',
          (_) => FakeResponse.data({'message': 'sent', 'devOtp': '135790'}),
        );
      await pumpApp(
        tester,
        api: api,
        store: MemoryKeyValueStore({'onboarding.seen': 'true'}),
      );
      await pumpUntilFound(tester, find.byType(LoginScreen));
      await tester.enterText(field(S.email), 'new@example.test');
      await tester.enterText(field(S.password), 'Sunrise2026');
      await tester.tap(find.widgetWithText(FilledButton, S.logIn));

      await pumpUntilFound(tester, find.byType(VerifyEmailScreen));
      expect(find.text(S.verifyBody('new@example.test')), findsOneWidget);
      expect(find.text(DevStrings.devOtp('135790')), findsOneWidget);
      expect(api.calls('POST', '/auth/resend-otp').single.data, {
        'email': 'new@example.test',
        'purpose': 'VERIFY_EMAIL',
      });
      expect(
        find.textContaining('Send a new code in'),
        findsOneWidget,
      ); // 60 s cooldown
    },
  );

  testWidgets('a returning user with an incomplete profile resumes setup; '
      'an expired session returns to login', (tester) async {
    final store = MemoryKeyValueStore(signedInValues());
    await pumpApp(tester, api: FakeBackend().api, store: store);
    await pumpUntilFound(tester, find.byType(ProfileSetupScreen));
    await pumpUntilFound(tester, find.text(S.displayName));

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ProfileSetupScreen)),
    );
    container.read(sessionEventsProvider).notifyExpired();
    await pumpUntilFound(tester, find.byType(LoginScreen));
    expect(find.text(S.sessionEnded), findsOneWidget);
    expect(store.values.containsKey('auth.access_token'), isFalse);
  });

  testWidgets('a returning user with a complete profile lands on Discover', (
    tester,
  ) async {
    await pumpApp(
      tester,
      api: FakeBackend(profileComplete: true).api,
      store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
    );
    await pumpUntilFound(tester, find.byType(DiscoverScreen));
    await pumpUntilFound(tester, find.text(S.noOneNew));
    expect(find.text(S.tabConnections), findsOneWidget); // the tab bar
  });

  testWidgets('log out during setup asks for confirmation', (tester) async {
    final api = FakeBackend().api
      ..on('POST', '/auth/logout', (_) => const FakeResponse(204));
    await pumpApp(
      tester,
      api: api,
      store: MemoryKeyValueStore(signedInValues()),
    );
    await pumpUntilFound(tester, find.text(S.displayName));
    final logOut = find.widgetWithText(TextButton, S.logOut);

    await tester.tap(logOut);
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.cancel));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    expect(api.calls('POST', '/auth/logout'), isEmpty);

    await tester.tap(logOut);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(S.logOut),
      ),
    );
    await pumpUntilFound(tester, find.byType(LoginScreen));
    expect(api.calls('POST', '/auth/logout'), hasLength(1));
  });
}
