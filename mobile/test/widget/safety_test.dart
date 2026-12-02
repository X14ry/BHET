import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/chat/presentation/screens/chat_screen.dart';
import 'package:bhet/features/connections/presentation/screens/connections_screen.dart';
import 'package:bhet/features/discovery/presentation/screens/profile_detail_screen.dart';
import 'package:bhet/features/safety/presentation/screens/blocked_users_screen.dart';
import 'package:bhet/features/safety/presentation/screens/report_screen.dart';
import 'package:bhet/features/safety/presentation/screens/safety_center_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

const chatId = 500;

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder sheetOption(String label) =>
    find.descendant(of: find.byType(BottomSheet), matching: find.text(label));

Finder dialogButton(String label) =>
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label));

Future<FakeBackend> pumpWith(
  WidgetTester tester,
  FakeBackend backend, [
  String? location,
]) async {
  await pumpApp(
    tester,
    api: backend.api,
    store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
  );
  await tester.pumpAndSettle();
  if (location != null) await goTo(tester, location);
  return backend;
}

FakeBackend withCards() =>
    FakeBackend(profileComplete: true)
      ..cards.addAll([cardJson(7, 'Bikash'), cardJson(8, 'Sita')]);

FakeBackend withChat() =>
    FakeBackend(profileComplete: true)..addConnection(cardJson(8, 'Sita'));

void main() {
  group('from a discovery card', () {
    testWidgets('the shield opens the menu: Hide, Block, Report, tips; '
        'no Unmatch without a connection', (tester) async {
      await pumpWith(tester, withCards());
      await tapVisible(tester, find.byTooltip(S.safetyFor('Bikash')));
      for (final label in [S.hideOption, S.block, S.report, S.safetyTips]) {
        expect(sheetOption(label), findsOneWidget, reason: label);
      }
      expect(sheetOption(S.unmatch), findsNothing);
    });

    testWidgets('Hide sends HIDE and the next card shows', (tester) async {
      final backend = await pumpWith(tester, withCards());
      await tapVisible(tester, find.byTooltip(S.safetyFor('Bikash')));
      await tapVisible(tester, sheetOption(S.hideOption));
      expect(backend.api.calls('POST', '/interactions').single.data, {
        'toUserId': 7,
        'type': 'HIDE',
      });
      expect(find.text(S.hidden), findsOneWidget);
      expect(find.text('Sita, 24'), findsOneWidget);
    });

    testWidgets('Block asks first, then removes the card', (tester) async {
      final backend = await pumpWith(tester, withCards());
      await tapVisible(tester, find.byTooltip(S.safetyFor('Bikash')));
      await tapVisible(tester, sheetOption(S.block));
      expect(find.text(S.blockQuestion('Bikash')), findsOneWidget);
      await tapVisible(tester, dialogButton(S.cancel));
      expect(backend.api.calls('POST', '/safety/block'), isEmpty);
      expect(find.text('Bikash, 24'), findsOneWidget);

      await tapVisible(tester, find.byTooltip(S.safetyFor('Bikash')));
      await tapVisible(tester, sheetOption(S.block));
      await tapVisible(tester, dialogButton(S.block));
      expect(backend.api.calls('POST', '/safety/block').single.data, {
        'userId': 7,
      });
      expect(find.text(S.blocked('Bikash')), findsOneWidget);
      expect(find.text('Bikash, 24'), findsNothing);
      expect(find.text('Sita, 24'), findsOneWidget);
    });

    testWidgets('Report: a reason is required; also block is on by default', (
      tester,
    ) async {
      final backend = await pumpWith(tester, withCards());
      await tapVisible(tester, find.byTooltip(S.safetyFor('Bikash')));
      await tapVisible(tester, sheetOption(S.report)); // second tap: the form
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(find.text(S.reportTitle('Bikash')), findsOneWidget);
      for (final r in FakeBackend.reportReasons) {
        expect(find.text(r['label']!), findsOneWidget);
      }

      await tapVisible(tester, find.widgetWithText(FilledButton, S.sendReport));
      expect(find.text(S.reportReasonRequired), findsOneWidget);
      expect(backend.api.calls('POST', '/safety/report'), isEmpty);

      await tapVisible(tester, find.text('Pressure to share location'));
      await tester.enterText(
        find.widgetWithText(TextField, S.reportDetails),
        'Kept asking where I live',
      );
      await tapVisible(tester, find.widgetWithText(FilledButton, S.sendReport));
      expect(backend.api.calls('POST', '/safety/report').single.data, {
        'userId': 7,
        'reason': 'LOCATION_PRESSURE',
        'details': 'Kept asking where I live',
        'alsoBlock': true,
      });
      expect(find.byType(ReportScreen), findsNothing);
      expect(find.text(S.reportSentBlocked), findsOneWidget);
      expect(find.text('Bikash, 24'), findsNothing);
    });

    testWidgets('the full profile has the shield too', (tester) async {
      final backend = await pumpWith(tester, withCards());
      await tapVisible(tester, find.text('Bikash, 24'));
      expect(find.byType(ProfileDetailScreen), findsOneWidget);
      await tapVisible(tester, find.byTooltip(S.safetyFor('Bikash')).last);
      await tapVisible(tester, sheetOption(S.block));
      await tapVisible(tester, dialogButton(S.block));
      expect(backend.api.calls('POST', '/safety/block'), hasLength(1));
      expect(find.byType(ProfileDetailScreen), findsNothing);
      expect(find.text('Sita, 24'), findsOneWidget);
    });
  });

  group('from a chat', () {
    testWidgets('Unmatch asks first, ends the chat and leaves it', (
      tester,
    ) async {
      final backend = await pumpWith(
        tester,
        withChat(),
        '/connections/$chatId',
      );
      expect(find.byType(ChatScreen), findsOneWidget);
      await tapVisible(tester, find.byTooltip(S.safetyFor('Sita')));
      expect(sheetOption(S.hideOption), findsNothing);
      await tapVisible(tester, sheetOption(S.unmatch));
      expect(find.text(S.unmatchQuestion('Sita')), findsOneWidget);
      await tapVisible(tester, dialogButton(S.unmatch));

      expect(backend.api.calls('DELETE', '/connections/$chatId'), hasLength(1));
      expect(find.byType(ConnectionsScreen), findsOneWidget);
      expect(find.text(S.unmatched('Sita')), findsOneWidget);
      expect(find.text(S.noConnections), findsOneWidget);
    });

    testWidgets('Block from the chat leaves it', (tester) async {
      final backend = await pumpWith(
        tester,
        withChat(),
        '/connections/$chatId',
      );
      await tapVisible(tester, find.byTooltip(S.safetyFor('Sita')));
      await tapVisible(tester, sheetOption(S.block));
      await tapVisible(tester, dialogButton(S.block));
      expect(backend.blockedIds, {8});
      expect(find.byType(ConnectionsScreen), findsOneWidget);
      expect(find.text(S.noConnections), findsOneWidget);
    });

    testWidgets('a report without blocking keeps the chat and names it', (
      tester,
    ) async {
      final backend = await pumpWith(
        tester,
        withChat(),
        '/connections/$chatId',
      );
      await tapVisible(tester, find.byTooltip(S.safetyFor('Sita')));
      await tapVisible(tester, sheetOption(S.report));
      await tapVisible(tester, find.text('Scam or spam'));
      await tapVisible(
        tester,
        find.widgetWithText(SwitchListTile, S.alsoBlock),
      );
      await tapVisible(tester, find.widgetWithText(FilledButton, S.sendReport));
      expect(backend.api.calls('POST', '/safety/report').single.data, {
        'userId': 8,
        'reason': 'SCAM_SPAM',
        'connectionId': chatId,
      });
      expect(find.text(S.reportSent), findsOneWidget);
      expect(find.byType(ChatScreen), findsOneWidget);
    });

    testWidgets('Safety tips open the Safety Center', (tester) async {
      await pumpWith(tester, withChat(), '/connections/$chatId');
      await tapVisible(tester, find.byTooltip(S.safetyFor('Sita')));
      await tapVisible(tester, sheetOption(S.safetyTips));
      expect(find.byType(SafetyCenterScreen), findsOneWidget);
      expect(find.text(S.emergency), findsOneWidget);
      for (final (title, _) in S.tips) {
        expect(find.text(title), findsOneWidget);
      }
    });
  });

  testWidgets('Blocked users: listed, unblock asks first', (tester) async {
    final backend = FakeBackend(profileComplete: true)
      ..addConnection(cardJson(8, 'Sita'));
    await pumpWith(tester, backend, '/connections/$chatId');
    await tapVisible(tester, find.byTooltip(S.safetyFor('Sita')));
    await tapVisible(tester, sheetOption(S.block));
    await tapVisible(tester, dialogButton(S.block));

    await tapVisible(tester, find.text(S.tabProfile));
    // Blocked users: Settings -> Privacy & security.
    await tapVisible(tester, find.byTooltip(S.settings));
    await tester.scrollUntilVisible(find.text(S.privacySecurity), 200);
    await tapVisible(tester, find.text(S.privacySecurity));
    await tester.scrollUntilVisible(find.text(S.blockedUsers), 200);
    await tapVisible(tester, find.text(S.blockedUsers));
    expect(find.byType(BlockedUsersScreen), findsOneWidget);
    expect(find.text('Sita'), findsOneWidget);

    await tapVisible(tester, find.bySemanticsLabel('${S.unblock} Sita'));
    await tapVisible(tester, dialogButton(S.cancel));
    expect(backend.blockedIds, {8});

    await tapVisible(tester, find.bySemanticsLabel('${S.unblock} Sita'));
    await tapVisible(tester, dialogButton(S.unblock));
    expect(backend.api.calls('DELETE', '/safety/block/8'), hasLength(1));
    expect(find.text(S.unblocked('Sita')), findsOneWidget);
    expect(find.text(S.noBlockedUsers), findsOneWidget);
  });

  testWidgets('the Profile tab links to the Safety Center', (tester) async {
    await pumpWith(tester, FakeBackend(profileComplete: true), '/profile');
    await tapVisible(tester, find.text(S.safetyCenter));
    expect(find.byType(SafetyCenterScreen), findsOneWidget);
    await tapVisible(tester, find.text(S.blockedUsers));
    expect(find.text(S.noBlockedUsers), findsOneWidget);
  });
}
