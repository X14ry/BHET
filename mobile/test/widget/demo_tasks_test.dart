// The five evaluation tasks of the README demo script (section "Demo
// script"), each followed tap by tap from the home tabs, exactly as the
// script describes them. If a label or a path in the app changes, these
// tests fail and the demo script needs the same change.
import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/widgets/intention_badge.dart';
import 'package:bhet/features/chat/presentation/screens/chat_screen.dart';
import 'package:bhet/features/discovery/presentation/screens/discover_screen.dart';
import 'package:bhet/features/discovery/presentation/screens/profile_detail_screen.dart';
import 'package:bhet/features/meetups/presentation/screens/meetup_detail_screen.dart';
import 'package:bhet/features/meetups/presentation/screens/plan_meetup_screen.dart';
import 'package:bhet/features/profile/presentation/screens/profile_tab_screen.dart';
import 'package:bhet/features/safety/presentation/screens/report_screen.dart';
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

/// Signed in as a user with a complete profile; the app opens on Discover.
Future<List<String>> pumpHome(WidgetTester tester, FakeBackend backend) async {
  final shared = <String>[];
  await pumpApp(
    tester,
    api: backend.api,
    store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
    sharer: (text, {origin}) async => shared.add(text),
  );
  await tester.pumpAndSettle();
  expect(find.byType(DiscoverScreen), findsOneWidget);
  return shared;
}

/// Opens the chat with Sita from the Connections tab.
Future<void> openChatWithSita(WidgetTester tester) async {
  await tapVisible(tester, find.text(S.tabConnections));
  await tapVisible(tester, find.text('Sita'));
  expect(find.byType(ChatScreen), findsOneWidget);
}

void main() {
  testWidgets('task 1: set intention (Profile -> Edit profile -> step 2)', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true); // starts as Friends
    await pumpHome(tester, backend);

    await tapVisible(tester, find.text(S.tabProfile));
    expect(find.byType(ProfileTabScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(IntentionBadge),
        matching: find.text('Friends'),
      ),
      findsOneWidget,
    );

    await tapVisible(tester, find.text(S.editProfileTitle));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.save));
    expect(find.text(S.stepOf(2, 4)), findsOneWidget);
    await tapVisible(tester, find.text(S.datingDescription));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.save));
    expect(backend.api.calls('PUT', '/me/profile').last.data, {
      'intention': 'DATING',
    });
    expect(backend.intention, 'DATING');

    // Back on the Profile tab, the badge (text + icon + colour) says Dating.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ProfileTabScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(IntentionBadge),
        matching: find.text('Dating'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('task 2: view why-shown on a card and on the full profile', (
    tester,
  ) async {
    const why = 'Also looking for friends. You both like Hiking and Music.';
    final backend = FakeBackend(profileComplete: true)
      ..cards.add(cardJson(7, 'Bikash', whyShown: why));
    await pumpHome(tester, backend);

    expect(find.text(S.whyShown), findsOneWidget);
    expect(find.text(why), findsOneWidget);
    expect(find.text('Jawalakhel, Lalitpur · Within 5 km'), findsOneWidget);

    await tapVisible(tester, find.text('Bikash, 24'));
    expect(find.byType(ProfileDetailScreen), findsOneWidget);
    expect(find.text(S.whyShown), findsOneWidget);
    expect(find.text(why), findsOneWidget);
    // Exact coordinates never appear anywhere: only area + distance band.
    expect(find.textContaining('°'), findsNothing);
  });

  testWidgets('task 3: plan a public meetup from the chat', (tester) async {
    final backend = FakeBackend(profileComplete: true)
      ..addConnection(cardJson(8, 'Sita'));
    await pumpHome(tester, backend);
    await openChatWithSita(tester);

    await tapVisible(tester, find.byTooltip(S.planMeetup));
    expect(find.byType(PlanMeetupScreen), findsOneWidget);
    expect(find.text(S.exactLocationNeverShared), findsOneWidget);
    // The only text field is the note: there is no address field.
    expect(find.byType(TextField), findsOneWidget);

    await tapVisible(tester, find.text('Patan Museum Cafe'));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.sendProposal));
    final body =
        backend.api.calls('POST', '/connections/$chatId/meetups').single.data
            as Map;
    expect(body['venueId'], isA<int>());
    expect(body.keys, isNot(contains('address')));

    expect(find.byType(MeetupDetailScreen), findsOneWidget);
    expect(find.text(S.waitingForAnswer), findsOneWidget);
  });

  testWidgets('task 4: share an accepted plan with a trusted contact', (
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
    backend.otherProposes(chatId);
    final shared = await pumpHome(tester, backend);

    // Activities tab -> Plans -> the plan -> Accept -> Share my plan.
    await tapVisible(tester, find.text(S.tabActivities));
    await tapVisible(tester, find.text(S.tabPlans));
    await tapVisible(tester, find.textContaining('Garden of Dreams').first);
    expect(find.byType(MeetupDetailScreen), findsOneWidget);
    await tapVisible(tester, find.widgetWithText(FilledButton, S.accept));
    expect(
      find.text(S.suggestedContacts('Didi (+9779812345678)')),
      findsOneWidget,
    );

    await tapVisible(tester, find.widgetWithText(FilledButton, S.shareMyPlan));
    expect(shared.single, startsWith('BHET meetup plan (shared for safety)'));
    expect(shared.single, contains('Garden of Dreams'));
    expect(shared.single, contains('Sita'));
  });

  testWidgets('task 5a: find Block and Report from a discovery card', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true)
      ..cards.addAll([cardJson(7, 'Bikash'), cardJson(9, 'Mina')]);
    await pumpHome(tester, backend);

    // Tap 1: the shield on the card. Tap 2: Report.
    await tapVisible(tester, find.byTooltip(S.safetyFor('Bikash')));
    expect(sheetOption(S.block), findsOneWidget);
    expect(sheetOption(S.report), findsOneWidget);
    await tapVisible(tester, sheetOption(S.report));
    expect(find.byType(ReportScreen), findsOneWidget);

    await tapVisible(tester, find.text('Fake profile'));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.sendReport));
    expect(backend.api.calls('POST', '/safety/report').single.data, {
      'userId': 7,
      'reason': 'FAKE_PROFILE',
      'alsoBlock': true,
    });
    expect(find.text(S.reportSentBlocked), findsOneWidget);
    expect(find.text('Bikash, 24'), findsNothing);
    expect(find.text('Mina, 24'), findsOneWidget);
  });

  testWidgets('task 5b: find Block from the chat menu', (tester) async {
    final backend = FakeBackend(profileComplete: true)
      ..addConnection(cardJson(8, 'Sita'));
    await pumpHome(tester, backend);
    await openChatWithSita(tester);

    // Tap 1: the shield in the chat app bar. Tap 2: Block (then confirm).
    await tapVisible(tester, find.byTooltip(S.safetyFor('Sita')));
    expect(sheetOption(S.report), findsOneWidget);
    await tapVisible(tester, sheetOption(S.block));
    expect(find.text(S.blockQuestion('Sita')), findsOneWidget);
    await tapVisible(tester, dialogButton(S.block));

    expect(backend.api.calls('POST', '/safety/block').single.data, {
      'userId': 8,
    });
    expect(find.byType(ChatScreen), findsNothing);
    expect(find.text(S.blocked('Sita')), findsOneWidget);
  });
}
