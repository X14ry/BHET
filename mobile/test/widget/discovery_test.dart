import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/features/chat/presentation/screens/chat_screen.dart';
import 'package:bhet/features/connections/presentation/screens/connection_detail_screen.dart';
import 'package:bhet/features/connections/presentation/screens/mutual_screen.dart';
import 'package:bhet/features/discovery/presentation/screens/discover_screen.dart';
import 'package:bhet/features/discovery/presentation/screens/profile_detail_screen.dart';
import 'package:bhet/features/preferences/presentation/screens/preferences_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder button(String label) => find.bySemanticsLabel(label);

/// A semantics node whose (possibly merged) label includes [text].
Finder semanticsContaining(String text) =>
    find.bySemanticsLabel(RegExp(RegExp.escape(text)));

Future<FakeBackend> pumpDiscover(
  WidgetTester tester,
  List<Map<String, dynamic>> cards, {
  void Function(FakeBackend backend)? setUp,
}) async {
  final backend = FakeBackend(profileComplete: true)..cards.addAll(cards);
  setUp?.call(backend);
  await pumpApp(
    tester,
    api: backend.api,
    store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
  );
  await tester.pumpAndSettle();
  expect(find.byType(DiscoverScreen), findsOneWidget);
  return backend;
}

List<Object?> sentInteractions(FakeBackend backend) => [
  for (final request in backend.api.calls('POST', '/interactions'))
    request.data,
];

void main() {
  testWidgets('a card shows who, why shown, shared interests and the badge', (
    tester,
  ) async {
    await pumpDiscover(tester, [
      cardJson(
        7,
        'Bikash',
        intention: 'DATING',
        bio: 'Coffee and long walks',
        whyShown: 'Also looking for dating. You both like Hiking.',
      ),
    ]);
    expect(find.text('Bikash, 24'), findsOneWidget);
    expect(find.text('Dating'), findsOneWidget); // intention badge
    expect(find.text('Jawalakhel, Lalitpur · Within 5 km'), findsOneWidget);
    expect(
      // Read as part of the card, which screen readers announce as one item.
      semanticsContaining(
        '${S.whyShown}: Also looking for dating. You both like Hiking.',
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(Chip, 'Hiking'), findsOneWidget);
    expect(find.text('Coffee and long walks'), findsOneWidget);
    // Labelled actions for screen readers.
    expect(button(S.likeLabel('Bikash')), findsOneWidget);
    expect(button(S.passLabel('Bikash')), findsOneWidget);
    expect(button(S.hideLabel('Bikash')), findsOneWidget);
  });

  testWidgets('pass and hide move on to the next card', (tester) async {
    final backend = await pumpDiscover(tester, [
      cardJson(7, 'Bikash'),
      cardJson(8, 'Sita'),
      cardJson(9, 'Ram'),
    ]);
    await tapVisible(tester, button(S.passLabel('Bikash')));
    expect(find.text('Sita, 24'), findsOneWidget);

    await tapVisible(tester, button(S.hideLabel('Sita')));
    expect(find.text(S.hidden), findsOneWidget);
    expect(find.text('Ram, 24'), findsOneWidget);
    expect(sentInteractions(backend), [
      {'toUserId': 7, 'type': 'PASS'},
      {'toUserId': 8, 'type': 'HIDE'},
    ]);
  });

  testWidgets('a refused action puts the card back and says why', (
    tester,
  ) async {
    await pumpDiscover(
      tester,
      [cardJson(7, 'Bikash'), cardJson(8, 'Sita')],
      setUp: (backend) => backend.interactionError = FakeResponse.error(
        429,
        'DAILY_LIKE_LIMIT',
        'You have used all 100 likes for today',
      ),
    );
    await tapVisible(tester, button(S.likeLabel('Bikash')));
    expect(find.text('You have used all 100 likes for today'), findsOneWidget);
    expect(find.text('Bikash, 24'), findsOneWidget);
  });

  testWidgets(
    'a mutual like opens "It\'s mutual!" with conversation starters',
    (tester) async {
      final backend = await pumpDiscover(tester, [
        cardJson(7, 'Bikash'),
        cardJson(8, 'Sita'),
      ], setUp: (backend) => backend.likedMe.add(8));
      // No match yet: just the next card.
      await tapVisible(tester, button(S.likeLabel('Bikash')));
      expect(find.byType(MutualScreen), findsNothing);
      expect(find.text('Sita, 24'), findsOneWidget);

      await tapVisible(tester, button(S.likeLabel('Sita')));
      expect(find.byType(MutualScreen), findsOneWidget);
      expect(find.text(S.mutualBody('Sita')), findsOneWidget);
      expect(
        find.text('What is the best momo place near you?'),
        findsOneWidget,
      );
      expect(find.widgetWithText(Chip, 'Hiking'), findsOneWidget);

      // "Say hello" opens the new chat with conversation starters.
      await tapVisible(tester, find.text(S.sayHelloAction));
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.text(S.chatEmpty), findsOneWidget);
      expect(backend.api.calls('GET', '/connections/500'), isNotEmpty);
      expect(
        backend.api.calls('GET', '/connections/500/messages'),
        hasLength(1),
      );
    },
  );

  testWidgets('a match on the last card still opens the mutual screen', (
    tester,
  ) async {
    // The card (and its buttons) leave the screen before the server answers.
    await pumpDiscover(
      tester,
      [cardJson(8, 'Sita')],
      setUp: (backend) => backend
        ..likedMe.add(8)
        ..interactionDelay = const Duration(milliseconds: 300),
    );
    await tapVisible(tester, button(S.likeLabel('Sita')));
    expect(find.byType(MutualScreen), findsOneWidget);
    expect(find.text(S.mutualBody('Sita')), findsOneWidget);

    await tapVisible(tester, find.text(S.keepDiscovering));
    expect(find.text(S.noOneNew), findsOneWidget);
  });

  testWidgets('a refusal on the last card still shows the server message', (
    tester,
  ) async {
    await pumpDiscover(
      tester,
      [cardJson(8, 'Sita')],
      setUp: (backend) => backend
        ..interactionDelay = const Duration(milliseconds: 300)
        ..interactionError = FakeResponse.error(
          429,
          'DAILY_LIKE_LIMIT',
          'You have used all 100 likes for today',
        ),
    );
    await tapVisible(tester, button(S.likeLabel('Sita')));
    expect(find.text('You have used all 100 likes for today'), findsOneWidget);
    expect(find.text('Sita, 24'), findsOneWidget); // back on the stack
  });

  testWidgets('the next page loads before the stack runs out', (tester) async {
    final backend = await pumpDiscover(tester, [
      for (var id = 1; id <= 5; id++) cardJson(id, 'User $id'),
    ], setUp: (backend) => backend.pageSize = 3);
    expect(backend.api.calls('GET', '/discovery'), hasLength(1));

    await tapVisible(tester, button(S.passLabel('User 1')));
    // 2 cards left (< 3): page 2 was fetched with the cursor.
    final pages = backend.api.calls('GET', '/discovery');
    expect(pages, hasLength(2));
    expect(pages.last.queryParameters['cursor'], '3');

    for (var id = 2; id <= 5; id++) {
      expect(find.text('User $id, 24'), findsOneWidget);
      await tapVisible(tester, button(S.passLabel('User $id')));
    }
    expect(find.text(S.noOneNew), findsOneWidget);
    expect(backend.api.calls('GET', '/discovery'), hasLength(2));
  });

  testWidgets('the full profile opens from the card and can like from there', (
    tester,
  ) async {
    final backend = await pumpDiscover(tester, [
      cardJson(7, 'Bikash', bio: 'Coffee and long walks'),
      cardJson(8, 'Sita'),
    ]);
    await tapVisible(tester, find.text('Bikash, 24'));
    expect(find.byType(ProfileDetailScreen), findsOneWidget);

    await tapVisible(tester, button(S.likeLabel('Bikash')));
    expect(find.byType(ProfileDetailScreen), findsNothing);
    expect(find.text('Sita, 24'), findsOneWidget);
    expect(sentInteractions(backend), [
      {'toUserId': 7, 'type': 'LIKE'},
    ]);
  });

  testWidgets('empty state links to preferences; saving reloads the cards', (
    tester,
  ) async {
    final backend = await pumpDiscover(tester, []);
    expect(find.text(S.noOneNew), findsOneWidget);

    await tapVisible(tester, find.text(S.adjustPreferences));
    expect(find.byType(PreferencesScreen), findsOneWidget);

    await tapVisible(tester, find.text('Dating'));
    await tapVisible(tester, find.text('Within 10 km'));
    await tapVisible(tester, find.widgetWithText(SwitchListTile, S.everyone));
    // Everyone off: all genders are pre-selected; keep only Woman.
    for (final label in ['Man', 'Non-binary', 'Another gender']) {
      await tapVisible(tester, find.widgetWithText(FilterChip, label));
    }
    await tapVisible(
      tester,
      find.widgetWithText(FilterChip, 'Prefer not to say'),
    );
    await tapVisible(tester, find.widgetWithText(FilledButton, S.save));

    expect(backend.api.calls('PUT', '/me/preferences').single.data, {
      'intentionFilter': 'DATING',
      'ageMin': 18,
      'ageMax': 99,
      'maxDistanceKm': 10,
      'showGender': ['WOMAN'],
    });
    expect(find.byType(DiscoverScreen), findsOneWidget);
    expect(find.text(S.saved), findsOneWidget);
    expect(backend.api.calls('GET', '/discovery'), hasLength(2));
  });

  testWidgets('removing every gender chip means everyone again', (
    tester,
  ) async {
    final backend = await pumpDiscover(tester, []);
    await tapVisible(tester, find.byTooltip(S.preferencesTitle));
    await tapVisible(tester, find.widgetWithText(SwitchListTile, S.everyone));
    for (final g in FakeBackend.genders) {
      await tapVisible(tester, find.widgetWithText(FilterChip, g['label']!));
    }
    expect(find.byType(FilterChip), findsNothing);
    await tapVisible(tester, find.widgetWithText(FilledButton, S.save));
    expect(
      (backend.api.calls('PUT', '/me/preferences').single.data
          as Map)['showGender'],
      isNull,
    );
  });

  testWidgets('a server error shows a retry that works', (tester) async {
    final backend = FakeBackend(profileComplete: true)
      ..cards.add(cardJson(7, 'Bikash'));
    backend.api.offline('GET', '/discovery');
    await pumpApp(
      tester,
      api: backend.api,
      store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
    );
    await tester.pumpAndSettle();
    expect(find.text('No connection'), findsOneWidget);

    backend.api.on(
      'GET',
      '/discovery',
      (_) => FakeResponse(200, {
        'data': backend.cards,
        'meta': {'nextCursor': null},
      }),
    );
    await tapVisible(tester, find.text(S.tryAgain));
    expect(find.text('Bikash, 24'), findsOneWidget);
  });

  group('connections', () {
    testWidgets('empty list explains how connections happen', (tester) async {
      await pumpDiscover(tester, []);
      await tapVisible(tester, find.text(S.tabConnections));
      expect(find.text(S.noConnections), findsOneWidget);
      expect(find.text(S.noConnectionsBody), findsOneWidget);
    });

    testWidgets('rows show badge, last message and unread count; '
        'a row opens the detail', (tester) async {
      await pumpDiscover(
        tester,
        [],
        setUp: (backend) {
          backend.addConnection(cardJson(8, 'Sita', intention: 'DATING'));
          backend.addConnection(
            cardJson(9, 'Ram'),
            lastMessage: {
              'id': 1,
              'body': 'Namaste! Free on Saturday?',
              'senderId': 9,
              'createdAt': '2026-11-26T08:15:00.000Z',
            },
            unreadCount: 2,
          );
        },
      );
      await tapVisible(tester, find.text(S.tabConnections));

      expect(find.text('Ram'), findsOneWidget);
      expect(find.text('Namaste! Free on Saturday?'), findsOneWidget);
      expect(semanticsContaining(S.unread(2)), findsOneWidget);
      expect(find.text('Sita'), findsOneWidget);
      expect(find.text(S.sayHello), findsOneWidget);
      expect(find.text('Dating'), findsOneWidget);
      expect(find.text('Friends'), findsOneWidget);
      // Newest first.
      expect(
        tester.getTopLeft(find.text('Ram')).dy,
        lessThan(tester.getTopLeft(find.text('Sita')).dy),
      );

      // A row opens the chat; its title opens the profile.
      await tapVisible(tester, find.text('Sita'));
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.text('Which trek is on your list?'), findsOneWidget);
      await tapVisible(tester, find.bySemanticsLabel('${S.viewProfile}: Sita'));
      expect(find.byType(ConnectionDetailScreen), findsOneWidget);
      expect(find.text('Sita, 24'), findsOneWidget);
      expect(find.text(S.icebreakers), findsOneWidget);
    });
  });
}
