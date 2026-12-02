import 'package:bhet/core/l10n/app_strings.dart';
import 'package:bhet/core/realtime/realtime_client.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/widgets/chat_bubble.dart';
import 'package:bhet/core/widgets/page_header.dart';
import 'package:bhet/features/chat/presentation/screens/chat_screen.dart';
import 'package:bhet/features/chat/providers/chat_controller.dart';
import 'package:bhet/features/connections/presentation/screens/connections_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_backend.dart';
import '../helpers/test_app.dart';

const chatId = 500;

FakeBackend chatBackend({int history = 0}) {
  final backend = FakeBackend(profileComplete: true);
  backend.addConnection(cardJson(8, 'Sita'));
  for (var i = 1; i <= history; i++) {
    backend.messages[chatId]!.add({
      'id': i,
      'connectionId': chatId,
      'senderId': i.isEven ? FakeBackend.myId : 8,
      'body': 'Old message $i',
      'clientId': null,
      'createdAt': '2026-11-26T08:00:00.000Z',
      'readAt': '2026-11-26T08:05:00.000Z',
    });
  }
  return backend;
}

Future<void> openChat(WidgetTester tester, FakeBackend backend) async {
  await pumpApp(
    tester,
    api: backend.api,
    store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
  );
  await tester.pumpAndSettle();
  await goTo(tester, '/connections/$chatId');
  expect(find.byType(ChatScreen), findsOneWidget);
}

Future<void> typeAndSend(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.byTooltip(S.send));
  await tester.pumpAndSettle();
}

/// The message list (reversed, so it scrolls up to older messages).
final messageList = find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.up,
);

/// Lets the 300 ms read delay run.
Future<void> settleReads(WidgetTester tester) async {
  await tester.pumpAndSettle(); // the chat has loaded and armed its timer
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a message is shown at once and sent over the socket', (
    tester,
  ) async {
    final backend = chatBackend();
    await openChat(tester, backend);
    expect(backend.realtime.sentOf('chat:join'), [
      {'connectionId': chatId},
    ]);
    // An empty chat offers conversation starters; one fills the field.
    expect(find.text(S.chatEmpty), findsOneWidget);
    // The starters sit in a row above the field that scrolls sideways.
    await tester.ensureVisible(find.text('Which trek is on your list?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Which trek is on your list?'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Which trek is on your list?',
    );

    await typeAndSend(tester, '  Namaste Sita!  ');
    final sent = backend.realtime.sentOf('chat:send').single;
    expect(sent['connectionId'], chatId);
    expect(sent['body'], 'Namaste Sita!');
    expect(
      sent['clientId'],
      matches(RegExp(r'^[A-Za-z0-9_-]{1,64}$')), // the server's rule
    );
    expect(find.text('Namaste Sita!'), findsOneWidget);
    expect(find.text(S.sending), findsNothing); // confirmed
    expect(backend.api.calls('POST', '/connections/$chatId/messages'), isEmpty);
    expect(backend.messages[chatId], hasLength(1));
    // The field is cleared and Send is disabled until there is text.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    // Once I have written, the starters make way.
    expect(find.text('Which trek is on your list?'), findsNothing);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send))
          .onPressed,
      isNull,
    );
  });

  testWidgets('incoming messages appear live and are marked read', (
    tester,
  ) async {
    final backend = chatBackend();
    await openChat(tester, backend);
    backend.receive(chatId, 'Hi! Free on Saturday?');
    await tester.pumpAndSettle();
    expect(find.text('Hi! Free on Saturday?'), findsOneWidget);
    await settleReads(tester);
    final read = backend.realtime.sentOf('chat:read').single;
    expect(read['upToMessageId'], backend.messages[chatId]!.last['id']);
  });

  testWidgets('typing shows for the other person and is sent for me', (
    tester,
  ) async {
    final backend = chatBackend();
    await openChat(tester, backend);
    backend.realtime.emit('chat:typing', {
      'connectionId': chatId,
      'userId': 8,
      'isTyping': true,
    });
    await tester.pumpAndSettle();
    expect(find.text(S.typing('Sita')), findsOneWidget);
    // A lost "stopped" event does not leave it on forever.
    await tester.pump(ChatController.typingShownFor);
    await tester.pumpAndSettle();
    expect(find.text(S.typing('Sita')), findsNothing);

    await tester.enterText(find.byType(TextField), 'Hel');
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    expect(backend.realtime.sentOf('chat:typing'), [
      {'connectionId': chatId, 'isTyping': true},
    ]);
    await tester.pump(ChatController.typingIdle);
    expect(backend.realtime.sentOf('chat:typing').last['isTyping'], false);
  });

  testWidgets('offline: a banner shows and sending uses REST', (tester) async {
    final backend = chatBackend();
    backend.realtime.setStatus(RealtimeStatus.connecting);
    await openChat(tester, backend);
    expect(find.text(S.connecting), findsOneWidget);

    await typeAndSend(tester, 'Sent without the socket');
    final post = backend.api.calls('POST', '/connections/$chatId/messages');
    expect((post.single.data as Map)['body'], 'Sent without the socket');
    expect((post.single.data as Map)['clientId'], isNotNull);
    expect(find.text('Sent without the socket'), findsOneWidget);
    expect(find.text(S.sending), findsNothing);
  });

  testWidgets('a socket timeout falls back to REST with the same client id', (
    tester,
  ) async {
    final backend = chatBackend();
    backend.realtime.on('chat:send', (_) => throw realtimeTimeout);
    await openChat(tester, backend);
    await typeAndSend(tester, 'Are you there?');

    final socketId = backend.realtime.sentOf('chat:send').single['clientId'];
    final rest = backend.api.calls('POST', '/connections/$chatId/messages');
    expect((rest.single.data as Map)['clientId'], socketId);
    expect(backend.messages[chatId], hasLength(1));
    expect(find.text('Are you there?'), findsOneWidget);
  });

  testWidgets('a refused message stays as "Not sent" with Retry and Delete', (
    tester,
  ) async {
    final backend = chatBackend()
      ..sendError = {
        'code': 'RATE_LIMITED',
        'message': 'You are sending messages too fast. Please slow down.',
      };
    await openChat(tester, backend);
    await typeAndSend(tester, 'First try');
    expect(
      find.text(
        '${S.notSent}: You are sending messages too fast. Please slow down.',
      ),
      findsOneWidget,
    );
    expect(backend.messages[chatId], isEmpty);

    backend.sendError = null;
    await tester.tap(find.text(S.retry));
    await tester.pumpAndSettle();
    final attempts = backend.realtime.sentOf('chat:send');
    expect(attempts, hasLength(2));
    expect(attempts[1]['clientId'], attempts[0]['clientId']);
    expect(find.text(S.retry), findsNothing);
    expect(backend.messages[chatId], hasLength(1));

    backend.sendError = {'code': 'VALIDATION_ERROR', 'message': 'Too long'};
    await typeAndSend(tester, 'Second');
    expect(find.text(S.discard), findsOneWidget);
    await tester.tap(find.text(S.discard));
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsNothing);
  });

  testWidgets('"Seen" appears under my last message the other person read', (
    tester,
  ) async {
    final backend = chatBackend();
    await openChat(tester, backend);
    await typeAndSend(tester, 'One');
    await typeAndSend(tester, 'Two');
    expect(find.text(S.seen), findsNothing);
    final first = backend.messages[chatId]!.first['id'] as int;
    backend.otherReads(chatId, first);
    await tester.pumpAndSettle();
    expect(find.text(S.seen), findsOneWidget);
    // Only under "One": the label sits in that bubble.
    expect(
      find.bySemanticsLabel(RegExp('^You: One\\..*${S.seen}\$')),
      findsOneWidget,
    );
  });

  testWidgets('after a reconnect it re-joins and shows messages it missed', (
    tester,
  ) async {
    final backend = chatBackend();
    await openChat(tester, backend);
    backend.realtime.setStatus(RealtimeStatus.connecting);
    await tester.pumpAndSettle();
    expect(find.text(S.connecting), findsOneWidget);
    // Written while the socket was down: no live event reached the app.
    backend.messages[chatId]!.add({
      'id': 4242,
      'connectionId': chatId,
      'senderId': 8,
      'body': 'Did you get this?',
      'clientId': null,
      'createdAt': '2026-11-27T09:00:00.000Z',
      'readAt': null,
    });
    backend.realtime.setStatus(RealtimeStatus.connected);
    await tester.pumpAndSettle();
    expect(find.text('Did you get this?'), findsOneWidget);
    expect(find.text(S.connecting), findsNothing);
    expect(backend.realtime.sentOf('chat:join'), hasLength(2));
  });

  testWidgets('older messages load on request', (tester) async {
    final backend = chatBackend(history: 35);
    await openChat(tester, backend);
    expect(find.text('Old message 35'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(S.loadOlder),
      300,
      scrollable: messageList,
    );
    await tester.tap(find.text(S.loadOlder));
    await tester.pumpAndSettle();
    final pages = backend.api.calls('GET', '/connections/$chatId/messages');
    expect(pages, hasLength(2));
    expect(pages.last.queryParameters['before'], 6);
    expect(find.text(S.loadOlder), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Old message 1'),
      300,
      scrollable: messageList,
    );
  });

  testWidgets('a chat that ends while open says so and stops the composer', (
    tester,
  ) async {
    final backend = chatBackend();
    await openChat(tester, backend);
    backend.realtime.emit('connection:removed', {
      'connectionId': chatId,
      'reason': 'UNMATCHED',
    });
    await tester.pumpAndSettle();
    expect(find.text(S.chatEnded), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.byTooltip(S.planMeetup), findsNothing);
  });

  testWidgets('the connections list and tab badge update live', (tester) async {
    final backend = chatBackend();
    await pumpApp(
      tester,
      api: backend.api,
      store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
    );
    await tester.pumpAndSettle();
    await goTo(tester, '/connections');
    expect(find.byType(ConnectionsScreen), findsOneWidget);
    expect(find.text(S.sayHello), findsOneWidget);

    backend.receive(chatId, 'Hello from Sita');
    await tester.pumpAndSettle();
    expect(find.text('Hello from Sita'), findsOneWidget);
    expect(
      find.byTooltip('${S.tabConnections}, ${S.unread(1)}'),
      findsOneWidget,
    );

    // Opening the chat reads it; the badge goes.
    await tester.tap(find.text('Hello from Sita'));
    await settleReads(tester);
    expect(find.byTooltip('${S.tabConnections}, ${S.unread(1)}'), findsNothing);
  });

  testWidgets('a run from one person is grouped under one day divider', (
    tester,
  ) async {
    final backend = chatBackend();
    await openChat(tester, backend);
    // The chat starts with a safety tip that links to the safety center.
    expect(find.text(S.chatSafetyTip), findsOneWidget);

    backend
      ..receive(chatId, 'First')
      ..receive(chatId, 'Second');
    await tester.pumpAndSettle();
    await typeAndSend(tester, 'Mine');
    final positions = {
      for (final bubble in tester.widgetList<ChatBubble>(
        find.byType(ChatBubble),
      ))
        bubble.text: bubble.position,
    };
    expect(positions, {
      'First': BubblePosition.first,
      'Second': BubblePosition.last,
      'Mine': BubblePosition.single,
    });
    expect(find.text(S.today), findsOneWidget);
    // The tip is still at the start of the conversation.
    expect(find.text(S.chatSafetyTip), findsOneWidget);
  });

  testWidgets('messages from different people or days are not grouped', (
    tester,
  ) async {
    final backend = chatBackend(history: 4);
    await openChat(tester, backend);
    expect(
      tester
          .widgetList<ChatBubble>(find.byType(ChatBubble))
          .map((b) => b.position),
      everyElement(BubblePosition.single),
    );
    // Not today: the divider shows the date instead.
    expect(find.text(S.today), findsNothing);
    expect(find.byType(ChatDayDivider), findsOneWidget);
  });

  testWidgets('Chats: "You:" before my last message, search by name', (
    tester,
  ) async {
    final backend = FakeBackend(profileComplete: true);
    backend
      ..addConnection(cardJson(8, 'Sita'))
      ..addConnection(
        cardJson(9, 'Ram'),
        lastMessage: {
          'id': 1,
          'body': 'See you at 5',
          'senderId': FakeBackend.myId,
          'createdAt': '2026-11-26T08:15:00.000Z',
        },
      );
    await pumpApp(
      tester,
      api: backend.api,
      store: MemoryKeyValueStore(signedInValues(profileComplete: true)),
    );
    await tester.pumpAndSettle();
    await goTo(tester, '/connections');
    expect(find.widgetWithText(PageHeader, S.chatsTitle), findsOneWidget);
    expect(find.text(S.youSaid('See you at 5')), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'ra');
    await tester.pump();
    expect(find.text('Ram'), findsOneWidget);
    expect(find.text('Sita'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zz');
    await tester.pump();
    expect(find.text(S.noChatsMatch('zz')), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(find.text('Ram'), findsOneWidget);
    expect(find.text('Sita'), findsOneWidget);
  });

  test('client ids are unique and fit the server rule', () {
    final ids = {for (var i = 0; i < 500; i++) ChatController.newClientId()};
    expect(ids, hasLength(500));
    for (final id in ids) {
      expect(id, matches(RegExp(r'^[A-Za-z0-9_-]{1,64}$')));
    }
    expect(chatEndedMessage('BLOCKED'), S.chatEndedBlocked);
    expect(chatEndedMessage('UNAVAILABLE'), S.chatEndedUnavailable);
    expect(chatEndedMessage('UNMATCHED'), S.chatEnded);
  });
}
