import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/meetups/presentation/screens/meetup_detail_screen.dart';
import 'package:bhet/features/meetups/presentation/screens/plan_meetup_screen.dart';
import 'package:bhet/features/meetups/presentation/screens/plans_screen.dart';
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

FakeBackend meetupBackend() =>
    FakeBackend(profileComplete: true)..addConnection(cardJson(8, 'Sita'));

Future<List<String>> pumpAt(
  WidgetTester tester,
  FakeBackend backend,
  String location,
) async {
  final shared = <String>[];
  await pumpApp(
    tester,
    api: backend.api,
    store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
    sharer: (text, {origin}) async => shared.add(text),
  );
  await tester.pumpAndSettle();
  await goTo(tester, location);
  return shared;
}

void main() {
  test('a meetup time must be 15 minutes to 90 days ahead', () {
    final now = DateTime(2026, 11, 27, 12);
    expect(
      PlanMeetupScreen.validateTime(now.add(const Duration(minutes: 10)), now),
      S.timeTooSoon,
    );
    expect(
      PlanMeetupScreen.validateTime(now.add(const Duration(minutes: 15)), now),
      isNull,
    );
    expect(
      PlanMeetupScreen.validateTime(now.add(const Duration(days: 91)), now),
      S.timeTooLate,
    );
  });

  testWidgets('plan a meetup from the chat: public venues only, then '
      'the plan waits for an answer', (tester) async {
    final backend = meetupBackend();
    await pumpAt(tester, backend, '/connections/$chatId');
    await tapVisible(tester, find.byTooltip(S.planMeetup));
    expect(find.byType(PlanMeetupScreen), findsOneWidget);
    expect(find.text(S.exactLocationNeverShared), findsOneWidget);
    // No address field anywhere: only the note.
    expect(find.byType(TextField), findsOneWidget);

    // Starts with the user's own area (Jawalakhel): one venue there.
    expect(find.text('Patan Museum Cafe'), findsOneWidget);
    expect(find.text('Garden of Dreams'), findsNothing);
    expect(
      backend.api.calls('GET', '/venues').last.queryParameters['areaId'],
      1,
    );
    // Filters: any area + parks.
    await tapVisible(tester, find.text('Jawalakhel, Lalitpur').first);
    await tester.tap(find.text(S.anyArea).last);
    await tester.pumpAndSettle();
    await tapVisible(tester, find.widgetWithText(ChoiceChip, 'Park'));
    expect(
      backend.api.calls('GET', '/venues').last.queryParameters,
      containsPair('category', 'PARK'),
    );
    expect(find.text('Garden of Dreams'), findsOneWidget);
    expect(find.text('Patan Museum Cafe'), findsNothing);

    // A venue is required.
    await tapVisible(tester, find.widgetWithText(FilledButton, S.sendProposal));
    expect(find.text(S.venueRequired), findsOneWidget);
    expect(backend.api.calls('POST', '/connections/$chatId/meetups'), isEmpty);

    await tapVisible(tester, find.text('Garden of Dreams'));
    await tester.enterText(find.byType(TextField), "I'll wear a red jacket");
    await tapVisible(tester, find.widgetWithText(FilledButton, S.sendProposal));

    final body =
        backend.api.calls('POST', '/connections/$chatId/meetups').single.data
            as Map;
    expect(body['venueId'], 1);
    expect(body['note'], "I'll wear a red jacket");
    expect(body.containsKey('replacesPlanId'), isFalse);
    // Sent in UTC with a zone; the default is tomorrow at 4 pm local time.
    final at = body['scheduledAt'] as String;
    expect(at, endsWith('Z'));
    final local = DateTime.parse(at).toLocal();
    expect(local.hour, 16);
    expect(local.isAfter(DateTime.now()), isTrue);

    expect(find.byType(MeetupDetailScreen), findsOneWidget);
    expect(find.text(S.waitingForAnswer), findsOneWidget);
    expect(find.text(S.withdraw), findsOneWidget);
    expect(find.text(S.accept), findsNothing);
    expect(find.text(S.shareMyPlan), findsNothing);

    // Back in the chat, the open plan is shown at the top.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('Garden of Dreams ·'), findsOneWidget);
    expect(find.text(S.waitingForAnswer), findsOneWidget);
  });

  testWidgets('their proposal: accept, then share the plan with a trusted '
      'contact', (tester) async {
    final backend = meetupBackend()
      ..trustedContacts.add({
        'id': 1,
        'name': 'Didi',
        'phone': '+9779812345678',
        'email': null,
      });
    final plan = backend.otherProposes(chatId, note: 'Near the gate');
    final shared = await pumpAt(tester, backend, '/connections/$chatId');

    expect(find.text(S.theyProposed), findsOneWidget);
    await tapVisible(tester, find.textContaining('Garden of Dreams ·'));
    expect(find.byType(MeetupDetailScreen), findsOneWidget);
    expect(find.text('Near the gate'), findsOneWidget);
    expect(find.text(S.meetupWith('Sita')), findsOneWidget);
    expect(find.text(S.decline), findsOneWidget);
    expect(find.text(S.proposeChange), findsOneWidget);

    await tapVisible(tester, find.widgetWithText(FilledButton, S.accept));
    expect(backend.api.calls('PATCH', '/meetups/${plan['id']}').single.data, {
      'action': 'ACCEPT',
    });
    expect(find.text(S.accepted), findsOneWidget);
    expect(find.text(S.accept), findsNothing);
    expect(
      find.text(S.suggestedContacts('Didi (+9779812345678)')),
      findsOneWidget,
    );

    await tapVisible(tester, find.widgetWithText(FilledButton, S.shareMyPlan));
    expect(shared.single, startsWith('BHET meetup plan (shared for safety)'));
    expect(shared.single, contains('Garden of Dreams'));
  });

  testWidgets('decline their proposal', (tester) async {
    final backend = meetupBackend();
    final plan = backend.otherProposes(chatId);
    await pumpAt(tester, backend, '/meetups/${plan['id']}');
    await tapVisible(tester, find.widgetWithText(OutlinedButton, S.decline));
    expect(backend.api.calls('PATCH', '/meetups/${plan['id']}').single.data, {
      'action': 'DECLINE',
    });
    expect(find.text(S.declined), findsWidgets);
    expect(find.text(S.decline), findsNothing);
  });

  testWidgets('propose a change replaces their plan', (tester) async {
    final backend = meetupBackend();
    final plan = backend.otherProposes(chatId);
    await pumpAt(tester, backend, '/meetups/${plan['id']}');
    await tapVisible(tester, find.text(S.proposeChange));
    expect(find.byType(PlanMeetupScreen), findsOneWidget);
    await tapVisible(tester, find.text('Patan Museum Cafe'));
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, S.proposeChange),
    );

    final body =
        backend.api.calls('POST', '/connections/$chatId/meetups').single.data
            as Map;
    expect(body['replacesPlanId'], plan['id']);
    expect(body['venueId'], 2);
    expect(plan['status'], 'DECLINED');
    expect(find.byType(MeetupDetailScreen), findsOneWidget);
    expect(find.text('Patan Museum Cafe'), findsOneWidget);
    expect(find.text(S.waitingForAnswer), findsOneWidget);
  });

  testWidgets('chat -> their plan -> propose a change -> back to the chat', (
    tester,
  ) async {
    // The real path: full-screen routes opened over the tabs.
    final backend = meetupBackend();
    backend.otherProposes(chatId);
    await pumpAt(tester, backend, '/connections/$chatId');
    await tapVisible(tester, find.textContaining('Garden of Dreams ·'));
    await tapVisible(tester, find.text(S.proposeChange));
    await tapVisible(tester, find.text('Patan Museum Cafe'));
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, S.proposeChange),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(MeetupDetailScreen), findsOneWidget);
    expect(find.text('Patan Museum Cafe'), findsOneWidget);
    // Back goes to the chat (not to the replaced plan), which shows the
    // new plan at the top.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(MeetupDetailScreen), findsNothing);
    expect(find.textContaining('Patan Museum Cafe ·'), findsOneWidget);
    expect(find.textContaining('Garden of Dreams'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('withdrawing my proposal asks first', (tester) async {
    final backend = meetupBackend();
    await pumpAt(tester, backend, '/plan-meetup/$chatId');
    await tapVisible(tester, find.text('Patan Museum Cafe'));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.sendProposal));
    final id = backend.plans.single['id'];

    await tapVisible(tester, find.text(S.withdraw));
    await tester.tap(find.text(S.keepPlan));
    await tester.pumpAndSettle();
    expect(backend.api.calls('PATCH', '/meetups/$id'), isEmpty);

    await tapVisible(tester, find.text(S.withdraw));
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(S.cancelPlan),
      ),
    );
    await tester.pumpAndSettle();
    expect(backend.api.calls('PATCH', '/meetups/$id').single.data, {
      'action': 'CANCEL',
    });
    expect(find.text(S.cancelled), findsWidgets);
  });

  testWidgets('a second open proposal is refused with the server message', (
    tester,
  ) async {
    final backend = meetupBackend();
    backend.otherProposes(chatId);
    await pumpAt(tester, backend, '/plan-meetup/$chatId');
    await tapVisible(tester, find.text('Patan Museum Cafe'));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.sendProposal));
    expect(
      find.text('There is already an open proposal in this chat'),
      findsOneWidget,
    );
    expect(find.byType(PlanMeetupScreen), findsOneWidget);
  });

  testWidgets('the Plans tab lists open plans with who and when', (
    tester,
  ) async {
    final backend = meetupBackend();
    await pumpAt(tester, backend, '/plans');
    expect(find.byType(PlansScreen), findsOneWidget);
    expect(find.text(S.noPlans), findsOneWidget);

    // Their proposal arrives live.
    backend.otherProposes(chatId);
    await tester.pumpAndSettle();
    expect(find.text('Garden of Dreams'), findsOneWidget);
    expect(find.text(S.meetupWith('Sita')), findsOneWidget);
    expect(find.text(S.theyProposed), findsOneWidget);

    await tapVisible(tester, find.text('Garden of Dreams'));
    expect(find.byType(MeetupDetailScreen), findsOneWidget);
  });

  testWidgets('when they accept my plan, the detail updates live', (
    tester,
  ) async {
    final backend = meetupBackend();
    await pumpAt(tester, backend, '/plan-meetup/$chatId');
    await tapVisible(tester, find.text('Patan Museum Cafe'));
    await tapVisible(tester, find.widgetWithText(FilledButton, S.sendProposal));
    expect(find.text(S.shareMyPlan), findsNothing);

    final plan = backend.plans.single..['status'] = 'ACCEPTED';
    backend.realtime.emit('meetup:updated', {
      'id': plan['id'],
      'connectionId': chatId,
    });
    await tester.pumpAndSettle();
    expect(find.text(S.shareMyPlan), findsOneWidget);
    expect(find.text(S.noTrustedContacts), findsOneWidget);
    expect(find.text(S.cancelPlan), findsOneWidget);
  });
}
