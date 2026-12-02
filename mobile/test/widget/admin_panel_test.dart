import 'package:bhet/core/config/app_config.dart';
import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/settings/presentation/screens/admin_panel_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

/// A signed-in user whose saved account has the ADMIN role.
Map<String, String> signedInAdmin() {
  final values = signedInValues(profileComplete: true);
  return {
    ...values,
    'auth.user': values['auth.user']!.replaceFirst(
      '"role":"USER"',
      '"role":"ADMIN"',
    ),
  };
}

Future<void> pumpAt(
  WidgetTester tester,
  Map<String, String> store,
  String location,
) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(
    tester,
    api: FakeBackend(profileComplete: true).api,
    store: MemoryKeyValueStore(store),
  );
  await tester.pumpAndSettle();
  await goTo(tester, location);
}

void main() {
  test('the panel is served by the API server at /admin/', () {
    expect(adminPanelUrl.toString(), '${AppConfig.serverOrigin}/admin/');
  });

  testWidgets('a moderator opens the web admin panel from Settings', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpAt(tester, signedInAdmin(), '/profile/settings');
    expect(find.text(S.sectionModeration), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    await tester.ensureVisible(find.text(S.adminPanel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(S.adminPanel));
    await tester.pumpAndSettle();
    expect(find.byType(AdminPanelScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('admin-panel-view')), findsOneWidget);
    expect(find.text('${AppConfig.serverOrigin}/admin/'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a moderator-only account opens straight into the admin panel '
      'and can log out there', (tester) async {
    final admin = signedInAdmin();
    await pumpApp(
      tester,
      api: FakeBackend().api,
      store: MemoryKeyValueStore({
        ...admin,
        'auth.user': admin['auth.user']!.replaceFirst(
          '"profileComplete":true',
          '"profileComplete":false',
        ),
      }),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AdminPanelScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('admin-panel-view')), findsOneWidget);

    // Nowhere else to go.
    await goTo(tester, '/discover');
    expect(find.byType(AdminPanelScreen), findsOneWidget);

    await tester.tap(find.byTooltip(S.logOut));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, S.logOut));
    await tester.pumpAndSettle();
    expect(find.text(S.logInTitle), findsOneWidget);
  });

  testWidgets('other users see no admin entry and are turned away', (
    tester,
  ) async {
    await pumpAt(
      tester,
      signedInValues(profileComplete: true),
      '/profile/settings',
    );
    expect(find.text(S.sectionModeration), findsNothing);
    expect(find.text(S.adminPanel), findsNothing);

    await goTo(tester, '/admin-panel');
    expect(find.text(S.adminOnlyTitle), findsOneWidget);
    expect(find.byKey(const ValueKey('admin-panel-view')), findsNothing);
  });
}
