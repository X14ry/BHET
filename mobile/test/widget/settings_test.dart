import 'dart:convert';

import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/auth/presentation/screens/login_screen.dart';
import 'package:bhet/features/notifications/data/models/notification_preferences.dart';
import 'package:bhet/features/notifications/presentation/screens/notification_settings_screen.dart';
import 'package:bhet/features/safety/presentation/screens/trusted_contacts_screen.dart';
import 'package:bhet/features/settings/presentation/screens/about_screen.dart';
import 'package:bhet/features/settings/presentation/screens/delete_account_screen.dart';
import 'package:bhet/features/settings/presentation/screens/export_data_screen.dart';
import 'package:bhet/features/settings/presentation/screens/privacy_security_screen.dart';
import 'package:bhet/features/settings/presentation/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/fake_platform.dart';
import '../helpers/test_app.dart';

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Scrolls the (lazy) settings list until [finder] is built, then taps it.
Future<void> tapInList(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tapVisible(tester, finder);
}

Finder dialogButton(String label) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label));

Future<MemoryKeyValueStore> pumpAt(
  WidgetTester tester,
  FakeBackend backend,
  String location, {
  TestPlatform? platform,
}) async {
  final store = MemoryKeyValueStore(signedInValues(profileComplete: true));
  await pumpApp(tester, api: backend.api, store: store, platform: platform);
  await tester.pumpAndSettle();
  await goTo(tester, location);
  return store;
}

void main() {
  testWidgets('the Profile tab opens Settings with every section', (
    tester,
  ) async {
    await pumpAt(tester, FakeBackend(profileComplete: true), '/profile');
    await tapVisible(tester, find.byTooltip(S.settings));
    expect(find.byType(SettingsScreen), findsOneWidget);
    for (final label in [
      S.sectionAccount,
      S.editProfileTitle,
      S.preferencesTitle,
      S.safety,
      S.privacySecurity,
      S.safetyCenter,
      S.notificationSettings,
      S.appearance,
      S.themeDark,
      S.aboutTitle,
      S.logOut,
    ]) {
      await tester.scrollUntilVisible(
        find.text(label),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      // scrollUntilVisible jumps without laying out; without this frame the
      // next drag can skip a short row.
      await tester.pump();
      expect(find.text(label), findsWidgets, reason: label);
    }
  });

  testWidgets('dark mode is applied at once and remembered', (tester) async {
    final store = await pumpAt(
      tester,
      FakeBackend(profileComplete: true),
      '/profile/settings',
    );
    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app().themeMode, ThemeMode.system);
    await tapInList(tester, find.text(S.themeDark));
    expect(app().themeMode, ThemeMode.dark);
    expect(store.values['settings.theme_mode'], 'dark');
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).brightness,
      Brightness.dark,
    );
  });

  testWidgets('a saved theme is used on the next start', (tester) async {
    await pumpApp(
      tester,
      api: FakeBackend(profileComplete: true).api,
      store: MemoryKeyValueStore({
        ...signedInValues(profileComplete: true),
        'settings.theme_mode': 'light',
      }),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );
  });

  testWidgets('Settings opens Privacy & security with every row', (
    tester,
  ) async {
    await pumpAt(
      tester,
      FakeBackend(profileComplete: true),
      '/profile/settings',
    );
    await tapInList(tester, find.text(S.privacySecurity));
    expect(find.byType(PrivacySecurityScreen), findsOneWidget);
    for (final label in [
      S.sectionPrivacy,
      S.showArea,
      S.noGps,
      S.sectionSecurity,
      S.changePassword,
      S.identityVerification,
      S.verificationNotVerified, // the row says the current status
      S.trustedContacts,
      S.blockedUsers,
      S.yourData,
      S.exportData,
      S.deleteAccount,
    ]) {
      await tester.scrollUntilVisible(
        find.text(label),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(find.text(label), findsWidgets, reason: label);
    }
  });

  testWidgets('privacy: hiding the neighbourhood saves showArea', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true);
    await pumpAt(tester, backend, '/privacy');
    expect(find.textContaining('Jawalakhel, Lalitpur'), findsOneWidget);
    await tapInList(tester, find.text(S.showArea));
    expect(backend.showArea, isFalse);
    expect(backend.api.calls('PUT', '/me/profile').single.data, {
      'showArea': false,
    });
    expect(find.text(S.showingCityOnly), findsOneWidget);
    expect(find.textContaining(S.othersSee('Lalitpur')), findsOneWidget);
  });

  group('trusted contacts', () {
    testWidgets('add needs a name and a phone or email; the server check '
        'shows next to the field', (tester) async {
      final backend = FakeBackend(profileComplete: true);
      await pumpAt(tester, backend, '/trusted-contacts');
      expect(find.byType(TrustedContactsScreen), findsOneWidget);
      expect(find.text(S.noContactsYet), findsOneWidget);

      await tapVisible(tester, find.text(S.addContact));
      expect(find.text(S.contactNameRequired), findsOneWidget);
      expect(find.text(S.contactReachRequired), findsOneWidget);
      expect(backend.api.calls('POST', '/me/trusted-contacts'), isEmpty);

      await tester.enterText(
        find.widgetWithText(TextFormField, S.contactName),
        'Didi',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, S.contactPhone),
        '12345',
      );
      await tapVisible(tester, find.text(S.addContact));
      expect(find.text(S.contactPhoneInvalid), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, S.contactPhone),
        '+977 981-234 5678',
      );
      await tapVisible(tester, find.text(S.addContact));
      expect(backend.trustedContacts.single['phone'], '+9779812345678');
      expect(find.text(S.contactAdded('Didi')), findsOneWidget);
      expect(find.text('+9779812345678'), findsOneWidget);
      // The form is empty again for the next one.
      expect(
        tester
            .widget<TextFormField>(
              find.widgetWithText(TextFormField, S.contactName),
            )
            .controller!
            .text,
        isEmpty,
      );
    });

    testWidgets('three is the limit; removing asks first', (tester) async {
      final backend = FakeBackend(profileComplete: true);
      await pumpAt(tester, backend, '/trusted-contacts');
      for (final name in ['Didi', 'Ram dai', 'Anu']) {
        await tester.enterText(
          find.widgetWithText(TextFormField, S.contactName),
          name,
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, S.contactEmail),
          '${name.split(' ').first.toLowerCase()}@example.test',
        );
        await tapVisible(tester, find.text(S.addContact));
        // The "added" snackbar floats over the button; close it.
        ScaffoldMessenger.of(tester.element(find.byType(TrustedContactsScreen)))
            .removeCurrentSnackBar();
        await tester.pumpAndSettle();
      }
      expect(backend.trustedContacts, hasLength(3));
      expect(find.text(S.contactLimitReached), findsOneWidget);
      expect(find.text(S.addContact), findsNothing);

      await tapVisible(tester, find.byTooltip(S.removeContact('Ram dai')));
      await tapVisible(tester, dialogButton(S.cancel));
      expect(backend.trustedContacts, hasLength(3));

      await tapVisible(tester, find.byTooltip(S.removeContact('Ram dai')));
      await tapVisible(tester, dialogButton(S.remove));
      expect(
        backend.api.calls('DELETE', '/me/trusted-contacts/2'),
        hasLength(1),
      );
      expect(find.text(S.contactRemoved('Ram dai')), findsOneWidget);
      expect(find.text('Ram dai'), findsNothing);
      expect(find.text(S.addContact), findsOneWidget);
    });

    testWidgets('an accepted plan suggests them and links here', (
      tester,
    ) async {
      final backend = FakeBackend(profileComplete: true)
        ..addConnection(cardJson(8, 'Sita'))
        ..trustedContacts.add({
          'id': 1,
          'name': 'Didi',
          'phone': '+9779812345678',
          'email': null,
        });
      backend.otherProposes(500, status: 'ACCEPTED');
      await pumpAt(tester, backend, '/meetups/900');
      expect(
        find.text(S.suggestedContacts('Didi (+9779812345678)')),
        findsOneWidget,
      );
      await tapVisible(tester, find.text(S.manageTrustedContacts));
      expect(find.byType(TrustedContactsScreen), findsOneWidget);
    });
  });

  testWidgets('export: downloads, opens the share sheet with a JSON file, '
      'and shows a summary', (tester) async {
    final backend = FakeBackend(profileComplete: true)
      ..addConnection(cardJson(8, 'Sita'));
    backend.receive(500, 'Namaste!');
    final platform = TestPlatform();
    await pumpAt(tester, backend, '/privacy', platform: platform);
    await tapInList(tester, find.text(S.exportData));
    expect(find.byType(ExportDataScreen), findsOneWidget);
    expect(find.text(S.exportWarning), findsOneWidget);

    await tapVisible(tester, find.text(S.downloadMyData));
    expect(backend.api.calls('GET', '/me/export'), hasLength(1));
    final file = platform.sharedFiles.single;
    expect(file.mimeType, 'application/json');
    expect(
      file.fileName,
      matches(RegExp(r'^bhet-export-\d{4}-\d\d-\d\d\.json$')),
    );
    final json = jsonDecode(utf8.decode(file.bytes)) as Map<String, dynamic>;
    expect(json['format'], 'bhet-export-v1');
    expect(json['messages'], hasLength(1));
    expect(find.text('Messages: 1'), findsOneWidget);
    expect(find.text('Connections: 1'), findsOneWidget);

    await tapVisible(tester, find.text(S.saveOrShareFile));
    expect(platform.sharedFiles, hasLength(2));
  });

  testWidgets('export failure is shown, nothing is shared', (tester) async {
    final backend = FakeBackend(profileComplete: true);
    backend.api.offline('GET', '/me/export');
    final platform = TestPlatform();
    await pumpAt(tester, backend, '/export-data', platform: platform);
    await tapVisible(tester, find.text(S.downloadMyData));
    expect(find.text(S.networkError), findsOneWidget);
    expect(platform.sharedFiles, isEmpty);
  });

  group('delete account', () {
    testWidgets('needs the tick and the password, and asks once more', (
      tester,
    ) async {
      final backend = FakeBackend(profileComplete: true);
      await pumpAt(tester, backend, '/delete-account');
      expect(find.byType(DeleteAccountScreen), findsOneWidget);

      await tapVisible(tester, find.text(S.deleteMyAccount));
      expect(find.text(S.passwordRequired), findsOneWidget);
      expect(find.text(S.deleteUnderstandRequired), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'Secret123');
      await tapVisible(tester, find.text(S.deleteUnderstand));
      await tapVisible(tester, find.text(S.deleteMyAccount));
      expect(find.text(S.deleteAccountQuestion), findsOneWidget);
      await tapVisible(tester, dialogButton(S.keepAccount));
      expect(backend.api.calls('DELETE', '/me'), isEmpty);
      expect(find.byType(DeleteAccountScreen), findsOneWidget);
    });

    testWidgets('a wrong password is shown on the field', (tester) async {
      final backend = FakeBackend(profileComplete: true);
      await pumpAt(tester, backend, '/delete-account');
      await tester.enterText(find.byType(TextFormField), 'wrong-pass1');
      await tapVisible(tester, find.text(S.deleteUnderstand));
      await tapVisible(tester, find.text(S.deleteMyAccount));
      await tapVisible(tester, dialogButton(S.deleteForever));
      expect(find.text('Password is incorrect'), findsOneWidget);
      expect(backend.accountDeleted, isFalse);
      expect(find.byType(DeleteAccountScreen), findsOneWidget);
    });

    testWidgets('deleting ends the session and says so on the login screen', (
      tester,
    ) async {
      final backend = FakeBackend(profileComplete: true);
      final platform = TestPlatform();
      final store = await pumpAt(
        tester,
        backend,
        '/privacy',
        platform: platform,
      );
      await tapInList(tester, find.text(S.deleteAccount));
      await tester.enterText(find.byType(TextFormField), 'Secret123');
      await tapVisible(tester, find.text(S.deleteUnderstand));
      await tapVisible(tester, find.text(S.deleteMyAccount));
      await tapVisible(tester, dialogButton(S.deleteForever));
      await pumpUntilFound(tester, find.byType(LoginScreen));

      expect(backend.accountDeleted, isTrue);
      expect(backend.api.calls('DELETE', '/me').single.data, {
        'password': 'Secret123',
      });
      expect(find.text(S.accountDeleted), findsOneWidget);
      expect(store.values['auth.refresh_token'], isNull);
      expect(store.values['auth.user'], isNull);
      expect(platform.notifier.cancelAllCalls, greaterThan(0));
    });
  });

  group('notification settings', () {
    testWidgets('explains before asking, then shows the result', (
      tester,
    ) async {
      final platform = TestPlatform(
        notifier: FakeLocalNotifier(allowed: false),
      );
      await pumpAt(
        tester,
        FakeBackend(profileComplete: true),
        '/notification-settings',
        platform: platform,
      );
      expect(find.byType(NotificationSettingsScreen), findsOneWidget);
      expect(platform.notifier.permissionRequests, 0);
      expect(find.text(S.notificationsBlocked), findsOneWidget);
      expect(find.text(S.pushUnavailable), findsOneWidget);

      await tapVisible(tester, find.text(S.allowNotifications));
      expect(platform.notifier.permissionRequests, 1);
      // The banner sits above the button that was scrolled to the top.
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.text(S.notificationsAllowed), findsOneWidget);
    });

    testWidgets('a refused permission leaves a way to the phone settings', (
      tester,
    ) async {
      final platform = TestPlatform(
        notifier: FakeLocalNotifier(allowed: false, grantOnRequest: false),
      );
      await pumpAt(
        tester,
        FakeBackend(profileComplete: true),
        '/notification-settings',
        platform: platform,
      );
      await tapVisible(tester, find.text(S.allowNotifications));
      expect(find.text(S.notificationsBlocked), findsOneWidget);
      await tapVisible(tester, find.text(S.openPhoneSettings));
      expect(platform.notifier.settingsOpened, 1);
    });

    testWidgets('topic switches are saved on this phone', (tester) async {
      final store = await pumpAt(
        tester,
        FakeBackend(profileComplete: true),
        '/notification-settings',
      );
      await tapInList(tester, find.text(NotificationTopic.messages.label));
      await tapInList(tester, find.text(NotificationTopic.checkins.label));
      final saved = NotificationPreferences.decode(
        store.values['settings.notifications'],
      );
      expect(saved.messages, isFalse);
      expect(saved.checkins, isFalse);
      expect(saved.meetups, isTrue);
      expect(find.text(S.checkinsOffWarning), findsOneWidget);
    });

    testWidgets('with Firebase, switching push off unregisters this phone', (
      tester,
    ) async {
      final backend = FakeBackend(profileComplete: true);
      final platform = TestPlatform(push: FakePushService(available: true));
      await pumpAt(
        tester,
        backend,
        '/notification-settings',
        platform: platform,
      );
      expect(backend.deviceTokens, {'fcm-token-1'});
      expect(find.text(S.pushUnavailable), findsNothing);

      await tapVisible(tester, find.text(S.pushNotifications).last);
      expect(backend.deviceTokens, isEmpty);
      expect(backend.api.calls('DELETE', '/me/device-token'), hasLength(1));
    });
  });

  testWidgets('About explains privacy and what the MVP does not do', (
    tester,
  ) async {
    await pumpAt(
      tester,
      FakeBackend(profileComplete: true),
      '/profile/settings',
    );
    await tapInList(tester, find.text(S.aboutTitle));
    expect(find.byType(AboutScreen), findsOneWidget);
    for (final (title, _) in S.aboutSections) {
      await tester.scrollUntilVisible(find.text(title), 100);
      expect(find.text(title), findsOneWidget);
    }
  });
}
