import 'package:bhet/core/config/app_config.dart';
import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/widgets/server_address_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

void main() {
  tearDown(() => AppConfig.useSavedBaseUrl(null));

  group('AppConfig server address', () {
    test('accepts an IP, IP:port, a URL or a full API address', () {
      const api = 'http://192.168.31.60:4000/api/v1';
      for (final input in [
        '192.168.31.60',
        ' 192.168.31.60:4000 ',
        'http://192.168.31.60:4000',
        'http://192.168.31.60:4000/api/v1',
      ]) {
        expect(AppConfig.normalizeServerAddress(input), api, reason: input);
      }
      expect(
        AppConfig.normalizeServerAddress('https://bhet.example.com'),
        'https://bhet.example.com:4000/api/v1',
      );
      expect(
        AppConfig.normalizeServerAddress('10.0.0.5:8080'),
        'http://10.0.0.5:8080/api/v1',
      );
      for (final bad in ['', '   ', 'ftp://x', 'http://', 'two words']) {
        expect(AppConfig.normalizeServerAddress(bad), isNull, reason: bad);
      }
    });

    test('a saved address wins over the built-in one', () {
      expect(AppConfig.apiBaseUrl, AppConfig.builtBaseUrl);
      AppConfig.useSavedBaseUrl('http://192.168.31.60:4000/api/v1');
      expect(AppConfig.apiBaseUrl, 'http://192.168.31.60:4000/api/v1');
      expect(AppConfig.serverOrigin, 'http://192.168.31.60:4000');
      expect(AppConfig.canChangeServer, isTrue);
      AppConfig.useSavedBaseUrl(null);
      expect(AppConfig.apiBaseUrl, AppConfig.builtBaseUrl);
    });
  });

  group('Change server address', () {
    Future<MemoryKeyValueStore> pumpUnreachable(
      WidgetTester tester, {
      ServerCheck? serverCheck,
    }) async {
      final backend = FakeBackend(profileComplete: true);
      backend.api.offline('GET', '/discovery');
      final store = MemoryKeyValueStore(signedInValues(profileComplete: true));
      await pumpApp(
        tester,
        api: backend.api,
        store: store,
        serverCheck: serverCheck,
      );
      await tester.pumpAndSettle();
      return store;
    }

    Future<void> openDialog(WidgetTester tester) async {
      expect(find.text('No connection'), findsOneWidget);
      await tester.ensureVisible(find.text(S.changeServerAddress));
      await tester.tap(find.text(S.changeServerAddress));
      await tester.pumpAndSettle();
      expect(find.text(S.serverAddressTitle), findsOneWidget);
    }

    testWidgets('"No connection" offers it; a working address is saved and '
        'used', (tester) async {
      final checked = <String>[];
      final store = await pumpUnreachable(
        tester,
        serverCheck: (url) async {
          checked.add(url);
          return true;
        },
      );
      await openDialog(tester);

      await tester.enterText(find.byType(TextField), '192.168.31.60');
      await tester.tap(find.widgetWithText(FilledButton, S.save));
      await tester.pumpAndSettle();

      expect(checked, ['http://192.168.31.60:4000/api/v1']);
      expect(
        store.values[AppConfig.savedAddressKey],
        'http://192.168.31.60:4000/api/v1',
      );
      expect(AppConfig.apiBaseUrl, 'http://192.168.31.60:4000/api/v1');
      expect(find.text(S.serverAddressTitle), findsNothing);
    });

    testWidgets('a wrong or silent address is not saved', (tester) async {
      final store = await pumpUnreachable(
        tester,
        serverCheck: (_) async => false,
      );
      await openDialog(tester);

      await tester.enterText(find.byType(TextField), 'not an address');
      await tester.tap(find.widgetWithText(FilledButton, S.save));
      await tester.pumpAndSettle();
      expect(find.text(S.serverAddressInvalid), findsOneWidget);

      await tester.enterText(find.byType(TextField), '192.168.1.99');
      await tester.tap(find.widgetWithText(FilledButton, S.save));
      await tester.pumpAndSettle();
      expect(
        find.text(S.serverAddressUnreachable('192.168.1.99:4000')),
        findsOneWidget,
      );
      expect(store.values.containsKey(AppConfig.savedAddressKey), isFalse);
      expect(AppConfig.savedBaseUrl, isNull);
    });

    testWidgets('Settings shows the address in use and can reset a saved one', (
      tester,
    ) async {
      AppConfig.useSavedBaseUrl('http://192.168.31.60:4000/api/v1');
      final store = MemoryKeyValueStore({
        ...signedInValues(profileComplete: true),
        AppConfig.savedAddressKey: 'http://192.168.31.60:4000/api/v1',
      });
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(
        tester,
        api: FakeBackend(profileComplete: true).api,
        store: store,
      );
      await tester.pumpAndSettle();
      await goTo(tester, '/profile/settings');
      await tester.ensureVisible(find.text('http://192.168.31.60:4000'));
      await tester.tap(find.text(S.serverAddressTitle));
      await tester.pumpAndSettle();

      await tester.tap(find.text(S.serverAddressReset));
      await tester.pumpAndSettle();
      expect(store.values.containsKey(AppConfig.savedAddressKey), isFalse);
      expect(AppConfig.apiBaseUrl, AppConfig.builtBaseUrl);
    });
  });
}
