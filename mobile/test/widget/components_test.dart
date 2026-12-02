import 'package:bhet/core/models/intention.dart';
import 'package:bhet/core/network/api_exception.dart';
import 'package:bhet/core/theme/app_theme.dart';
import 'package:bhet/core/widgets/activity_card.dart';
import 'package:bhet/core/widgets/avatar_stack.dart';
import 'package:bhet/core/widgets/bhet_app_bar.dart';
import 'package:bhet/core/widgets/bhet_bottom_nav.dart';
import 'package:bhet/core/widgets/bhet_button.dart';
import 'package:bhet/core/widgets/bhet_chip.dart';
import 'package:bhet/core/widgets/bhet_segmented.dart';
import 'package:bhet/core/widgets/bhet_text_field.dart';
import 'package:bhet/core/widgets/chat_bubble.dart';
import 'package:bhet/core/widgets/chat_composer.dart';
import 'package:bhet/core/widgets/chat_list_tile.dart';
import 'package:bhet/core/widgets/checklist_tile.dart';
import 'package:bhet/core/widgets/check_success.dart';
import 'package:bhet/core/widgets/bhet_logo.dart';
import 'package:bhet/core/widgets/empty_state.dart';
import 'package:bhet/core/widgets/entry_page.dart';
import 'package:bhet/core/widgets/error_state.dart';
import 'package:bhet/core/widgets/link_tile.dart';
import 'package:bhet/core/widgets/loading_skeleton.dart';
import 'package:bhet/core/widgets/network_photo.dart';
import 'package:bhet/core/widgets/notification_tile.dart';
import 'package:bhet/core/widgets/price_tag.dart';
import 'package:bhet/core/widgets/profile_card.dart';
import 'package:bhet/core/widgets/safety_bottom_sheet.dart';
import 'package:bhet/core/widgets/section_header.dart';
import 'package:bhet/core/widgets/status_badge.dart';
import 'package:bhet/core/widgets/step_progress.dart';
import 'package:bhet/core/widgets/tip_card.dart';
import 'package:bhet/features/dev/presentation/component_gallery_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps [child] in the BHET theme, with photos replaced by keyed boxes.
Future<void> pumpWidgetInApp(
  WidgetTester tester,
  Widget child, {
  bool dark = false,
  bool disableAnimations = false,
  bool scroll = true,
}) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        photoBuilderProvider.overrideWithValue(
          (context, url, fit) =>
              ColoredBox(key: ValueKey('photo:$url'), color: Colors.grey),
        ),
      ],
      child: MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: disableAnimations),
            child: Scaffold(
              body: scroll
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: child,
                    )
                  : Padding(padding: const EdgeInsets.all(16), child: child),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('BhetButton', () {
    testWidgets('each variant is the matching Material button', (tester) async {
      await pumpWidgetInApp(
        tester,
        Column(
          children: [
            BhetButton.primary(label: 'Primary', onPressed: () {}),
            BhetButton.secondary(label: 'Secondary', onPressed: () {}),
            BhetButton.danger(label: 'Danger', onPressed: () {}),
            BhetButton.outline(label: 'Outline', onPressed: () {}),
            BhetButton.text(label: 'Text', onPressed: () {}),
          ],
        ),
      );
      expect(find.widgetWithText(FilledButton, 'Primary'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Secondary'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Danger'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Outline'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Text'), findsOneWidget);

      final scheme = AppTheme.light().colorScheme;
      Color? fill(String label) {
        final button = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, label),
        );
        final style = button.style ?? AppTheme.light().filledButtonTheme.style;
        return style?.backgroundColor?.resolve({});
      }

      expect(fill('Secondary'), scheme.secondary);
      expect(fill('Danger'), scheme.error);
      // Full width, 52 dp tall.
      final size = tester.getSize(find.widgetWithText(FilledButton, 'Primary'));
      expect(size.height, 52);
      expect(size.width, tester.getSize(find.byType(Column)).width);
    });

    testWidgets('taps, loading and disabled', (tester) async {
      var taps = 0;
      Widget build({bool loading = false, bool enabled = true}) => BhetButton(
        label: 'Save',
        isLoading: loading,
        onPressed: enabled ? () => taps++ : null,
      );

      await pumpWidgetInApp(tester, build());
      await tester.tap(find.text('Save'));
      expect(taps, 1);

      await pumpWidgetInApp(tester, build(loading: true));
      expect(find.text('Save'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^Save, Loading')), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      expect(taps, 1);

      await pumpWidgetInApp(tester, build(enabled: false));
      await tester.tap(find.text('Save'));
      expect(taps, 1);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).enabled,
        isFalse,
      );
    });
  });

  testWidgets('BhetChip toggles and reports its state', (tester) async {
    var selected = false;
    await pumpWidgetInApp(
      tester,
      StatefulBuilder(
        builder: (context, setState) => BhetChip(
          label: 'Hiking',
          selected: selected,
          onSelected: (value) => setState(() => selected = value),
        ),
      ),
    );
    final chip = find.widgetWithText(FilterChip, 'Hiking');
    expect(tester.getSemantics(chip), isSemantics(isSelected: false));
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(selected, isTrue);
    expect(tester.getSemantics(chip), isSemantics(isSelected: true));
    // At least 48 dp tall to tap.
    expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));
  });

  testWidgets('BhetTag marks shared interests in words', (tester) async {
    await pumpWidgetInApp(
      tester,
      const Row(children: [BhetTag(label: 'Hiking', highlighted: true)]),
    );
    expect(find.bySemanticsLabel('Hiking, in common'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
  });

  testWidgets('BhetTextField shows label, helper and error', (tester) async {
    await pumpWidgetInApp(
      tester,
      const Column(
        children: [
          BhetTextField(label: 'Email', helperText: 'We send a code'),
          BhetTextField(label: 'Name', errorText: 'Enter your name'),
        ],
      ),
    );
    expect(find.widgetWithText(TextFormField, 'Email'), findsOneWidget);
    expect(find.text('We send a code'), findsOneWidget);
    expect(find.text('Enter your name'), findsOneWidget);
  });

  testWidgets('BhetSearchField clears what was typed', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final changes = <String>[];
    await pumpWidgetInApp(
      tester,
      BhetSearchField(
        controller: controller,
        hint: 'Search chats',
        onChanged: changes.add,
      ),
    );
    expect(find.byTooltip('Clear search'), findsNothing);
    await tester.enterText(find.byType(TextField), 'maya');
    await tester.pump();
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(changes.last, '');
  });

  testWidgets('BhetAppBar title is a heading with a subtitle', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          appBar: BhetAppBar(title: 'Chats', subtitle: '3 unread'),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.text('Chats')),
      isSemantics(isHeader: true),
    );
    expect(find.text('3 unread'), findsOneWidget);
  });

  group('BhetSegmentedControl', () {
    testWidgets('one selected segment; taps report the new value', (
      tester,
    ) async {
      final picked = <String>[];
      await pumpWidgetInApp(
        tester,
        BhetSegmentedControl<String>(
          segments: const [
            BhetSegment(value: 'F', label: 'Friends'),
            BhetSegment(value: 'D', label: 'Dating'),
          ],
          selected: 'F',
          onChanged: picked.add,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Friends')),
        isSemantics(isButton: true, isSelected: true, isEnabled: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Dating')),
        isSemantics(isButton: true, isSelected: false),
      );
      expect(
        tester.getSize(find.byType(BhetSegmentedControl<String>)).height,
        greaterThanOrEqualTo(48),
      );
      await tester.tap(find.text('Dating'));
      await tester.tap(find.text('Friends')); // already chosen: ignored
      expect(picked, ['D']);
    });

    testWidgets('null onChanged disables every segment', (tester) async {
      await pumpWidgetInApp(
        tester,
        const BhetSegmentedControl<String>(
          segments: [BhetSegment(value: 'F', label: 'Friends')],
          selected: null,
          onChanged: null,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Friends')),
        isSemantics(isButton: true, isEnabled: false, isSelected: false),
      );
    });
  });

  group('steps', () {
    testWidgets('StepProgress reads as one phrase', (tester) async {
      await pumpWidgetInApp(
        tester,
        const StepProgress(current: 2, total: 4, label: 'About you'),
      );
      expect(find.bySemanticsLabel('Step 2 of 4: About you'), findsOneWidget);
    });

    testWidgets('StepTabs shows done, current and later steps', (tester) async {
      final tapped = <int>[];
      await pumpWidgetInApp(
        tester,
        StepTabs(
          steps: const ['Activity', 'Time', 'Place', 'Pay'],
          current: 2,
          onStepTapped: tapped.add,
        ),
      );
      expect(
        find.bySemanticsLabel('Step 1 of 4, Activity, done'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Step 3 of 4, Place, current step'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Step 4 of 4, Pay, not started'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
      await tester.tap(find.text('Time'));
      await tester.tap(find.text('Pay'));
      expect(tapped, [1]);
    });
  });

  group('chat', () {
    testWidgets('my bubble is on the right and says its status', (
      tester,
    ) async {
      var retried = 0;
      await pumpWidgetInApp(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ChatBubble(
              text: 'Hi',
              isMine: true,
              senderName: 'Maya',
              time: '10:30',
              status: BubbleStatus.seen,
            ),
            const ChatBubble(
              text: 'Hello',
              isMine: false,
              senderName: 'Maya',
              time: '10:31',
            ),
            ChatBubble(
              text: 'Water?',
              isMine: true,
              senderName: 'Maya',
              status: BubbleStatus.failed,
              onRetry: () => retried++,
            ),
          ],
        ),
      );
      expect(find.bySemanticsLabel('You: Hi. 10:30. Seen'), findsOneWidget);
      expect(find.bySemanticsLabel('Maya: Hello. 10:31'), findsOneWidget);
      final width = tester.getSize(find.byType(Scaffold)).width;
      expect(tester.getTopRight(find.text('Hi')).dx, greaterThan(width / 2));
      expect(tester.getTopLeft(find.text('Hello')).dx, lessThan(width / 2));
      expect(find.text('Not sent. Tap to retry'), findsOneWidget);
      await tester.tap(find.text('Water?'));
      expect(retried, 1);
    });

    testWidgets('a grouped run shows the time only once', (tester) async {
      await pumpWidgetInApp(
        tester,
        const Column(
          children: [
            ChatBubble(
              text: 'One',
              isMine: false,
              senderName: 'Maya',
              time: '10:40',
              position: BubblePosition.first,
            ),
            ChatBubble(
              text: 'Two',
              isMine: false,
              senderName: 'Maya',
              time: '10:41',
              position: BubblePosition.last,
            ),
          ],
        ),
      );
      expect(find.text('10:40'), findsNothing);
      expect(find.text('10:41'), findsOneWidget);
    });

    testWidgets('ChatListTile speaks the unread count', (tester) async {
      var opened = 0;
      await pumpWidgetInApp(
        tester,
        ChatListTile(
          name: 'Maya Chen',
          lastMessage: 'See you there!',
          timeLabel: '10:42',
          unread: 2,
          onTap: () => opened++,
        ),
      );
      expect(
        find.bySemanticsLabel(
          'Maya Chen, 2 unread messages, last message: See you there!, 10:42',
        ),
        findsOneWidget,
      );
      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.text('Maya Chen'));
      expect(opened, 1);
    });

    testWidgets('"Seen" and "Not sent" show inside a run; actions stay '
        'tappable', (tester) async {
      final pressed = <String>[];
      await pumpWidgetInApp(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ChatBubble(
              text: 'One',
              isMine: true,
              senderName: 'Maya',
              time: '10:40',
              position: BubblePosition.first,
              status: BubbleStatus.seen,
            ),
            const ChatBubble(
              text: 'Two',
              isMine: true,
              senderName: 'Maya',
              time: '10:41',
              position: BubblePosition.middle,
              status: BubbleStatus.sent,
            ),
            ChatBubble(
              text: 'Three',
              isMine: true,
              senderName: 'Maya',
              time: '10:42',
              position: BubblePosition.last,
              status: BubbleStatus.failed,
              errorText: 'Too fast',
              actions: [
                TextButton(
                  onPressed: () => pressed.add('delete'),
                  child: const Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      );
      expect(find.text('Seen'), findsOneWidget);
      expect(find.text('10:41'), findsNothing); // sent, mid-run: no meta
      expect(find.text('Not sent: Too fast'), findsOneWidget);
      expect(
        find.bySemanticsLabel('You: Three. 10:42. Not sent: Too fast'),
        findsOneWidget,
      );
      await tester.tap(find.text('Delete'));
      expect(pressed, ['delete']);
    });

    testWidgets('ChatDayDivider says Today, Yesterday or the date', (
      tester,
    ) async {
      late BuildContext context;
      await pumpWidgetInApp(
        tester,
        Builder(
          builder: (c) {
            context = c;
            return const ChatDayDivider(label: 'Today');
          },
        ),
      );
      final now = DateTime(2026, 12, 1, 9);
      expect(ChatDayDivider.labelFor(context, now, now: now), 'Today');
      expect(
        ChatDayDivider.labelFor(context, DateTime(2026, 11, 30, 23), now: now),
        'Yesterday',
      );
      expect(
        ChatDayDivider.labelFor(context, DateTime(2026, 11, 26, 8), now: now),
        'Thu, Nov 26',
      );
      expect(find.bySemanticsLabel('Today'), findsOneWidget);
    });

    testWidgets('TypingIndicator names who is typing', (tester) async {
      await pumpWidgetInApp(tester, const TypingIndicator(name: 'Maya'));
      expect(find.text('Maya is typing'), findsOneWidget);
    });

    testWidgets('ChatComposer: Send needs text; a starter is handed back', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final used = <String>[];
      var sent = 0;
      Future<void> pump({required bool canSend}) => pumpWidgetInApp(
        tester,
        ChatComposer(
          controller: controller,
          canSend: canSend,
          onSend: () => sent++,
          suggestions: const ['Best momo?', 'Next trek?'],
          onSuggestion: used.add,
        ),
      );
      await pump(canSend: false);
      expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNull,
      );
      await tester.tap(find.text('Next trek?'));
      expect(used, ['Next trek?']);
      await pump(canSend: true);
      await tester.tap(find.byTooltip('Send'));
      expect(sent, 1);
    });

    testWidgets('TipCard reads as one item and runs its action', (
      tester,
    ) async {
      var opened = 0;
      await pumpWidgetInApp(
        tester,
        TipCard(
          label: 'Safety tip',
          message: 'Meet in a public place.',
          actionLabel: 'Safety tips',
          onAction: () => opened++,
        ),
      );
      expect(find.text('SAFETY TIP'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          RegExp(r'^Safety tip:\s+Meet in a public place\.$'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Safety tips'));
      expect(opened, 1);
    });

    testWidgets('UnreadBadge caps at 99+', (tester) async {
      await pumpWidgetInApp(
        tester,
        const Row(children: [UnreadBadge(count: 150)]),
      );
      expect(find.text('99+'), findsOneWidget);
    });
  });

  group('safety and settings', () {
    testWidgets('LinkGroup rows open, and a destructive row is red', (
      tester,
    ) async {
      final opened = <String>[];
      await pumpWidgetInApp(
        tester,
        LinkGroup(
          children: [
            LinkTile(
              icon: Icons.block_rounded,
              title: 'Blocked users',
              onTap: () => opened.add('blocked'),
            ),
            LinkTile(
              icon: Icons.delete_forever_outlined,
              title: 'Delete account',
              subtitle: 'Removes everything',
              destructive: true,
              onTap: () => opened.add('delete'),
            ),
          ],
        ),
      );
      expect(find.byType(Divider), findsOneWidget);
      await tester.tap(find.text('Blocked users'));
      await tester.tap(find.text('Delete account'));
      expect(opened, ['blocked', 'delete']);
      final context = tester.element(find.text('Delete account'));
      expect(
        tester.widget<Text>(find.text('Delete account')).style?.color,
        Theme.of(context).colorScheme.error,
      );
    });

    testWidgets('ChecklistTile says done or to do in words', (tester) async {
      var started = 0;
      await pumpWidgetInApp(
        tester,
        Column(
          children: [
            const ChecklistTile(
              title: 'Take a selfie',
              subtitle: 'A quick photo',
              done: true,
            ),
            ChecklistTile(
              title: 'Photo ID',
              subtitle: 'Citizenship card',
              done: false,
              onAction: () => started++,
            ),
          ],
        ),
      );
      expect(
        find.bySemanticsLabel(
          RegExp(r'^Take a selfie\s+Done\. A quick photo$'),
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'^Photo ID\s+To do\. Citizenship card$')),
        findsOneWidget,
      );
      expect(find.text('Done'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Start: Photo ID'));
      expect(started, 1);
    });

    testWidgets('a danger TipCard shows its heading as written, with extras', (
      tester,
    ) async {
      await pumpWidgetInApp(
        tester,
        const TipCard(
          tone: TipTone.danger,
          label: 'Need help right now?',
          message: 'Call Police 100.',
          child: Text('Share my plan'),
        ),
      );
      expect(find.text('Need help right now?'), findsOneWidget);
      expect(find.text('Share my plan'), findsOneWidget);
    });
  });

  group('notifications', () {
    testWidgets('NotificationTile: unread is spoken and bold; tap opens', (
      tester,
    ) async {
      var opened = 0;
      await pumpWidgetInApp(
        tester,
        Column(
          children: [
            NotificationTile(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'New message',
              body: 'Maya sent you a message',
              timeLabel: '10:42 AM',
              unread: true,
              onTap: () => opened++,
            ),
            const NotificationTile(
              icon: Icons.event_outlined,
              title: 'Meetup plan',
              body: 'Maya accepted your meetup plan',
              timeLabel: 'Nov 26',
              unread: false,
            ),
          ],
        ),
      );
      expect(
        find.bySemanticsLabel(
          'Unread. New message. Maya sent you a message. 10:42 AM',
        ),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(
          'Meetup plan. Maya accepted your meetup plan. Nov 26',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.text('New message')).style?.fontWeight,
        FontWeight.w800,
      );
      await tester.tap(find.text('New message'));
      expect(opened, 1);
    });
  });

  group('states', () {
    testWidgets('EmptyState runs both actions', (tester) async {
      final pressed = <String>[];
      await pumpWidgetInApp(
        tester,
        EmptyState(
          icon: Icons.person_search_outlined,
          title: 'No one nearby',
          message: 'Try wider filters.',
          primaryLabel: 'Expand filters',
          onPrimary: () => pressed.add('primary'),
          secondaryLabel: 'Not now',
          onSecondary: () => pressed.add('secondary'),
        ),
        scroll: false,
      );
      expect(
        tester.getSemantics(find.text('No one nearby')),
        isSemantics(isHeader: true),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Expand filters'));
      await tester.tap(find.widgetWithText(OutlinedButton, 'Not now'));
      expect(pressed, ['primary', 'secondary']);
    });

    testWidgets('ErrorState tells connection problems apart', (tester) async {
      var retries = 0;
      await pumpWidgetInApp(
        tester,
        ErrorState.from(
          const ApiException(
            kind: ApiErrorKind.network,
            code: 'NETWORK',
            message: 'Check your internet.',
          ),
          onRetry: () => retries++,
        ),
        scroll: false,
      );
      expect(find.text('No connection'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Try again'));
      expect(retries, 1);

      await pumpWidgetInApp(
        tester,
        const ErrorState(message: 'Server error'),
        scroll: false,
      );
      expect(
        find.bySemanticsLabel('Error: Something went wrong'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('LoadingSkeleton is one "Loading" announcement', (
      tester,
    ) async {
      await pumpWidgetInApp(
        tester,
        LoadingSkeleton.list(rows: 2, label: 'Loading chats'),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.bySemanticsLabel('Loading chats'), findsOneWidget);
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('LoadingSkeleton stays still with animations off', (
      tester,
    ) async {
      await pumpWidgetInApp(
        tester,
        const SizedBox(height: 400, child: LoadingSkeleton.card()),
        disableAnimations: true,
      );
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byType(ShaderMask), findsNothing);
    });

    testWidgets('CheckSuccess animates once', (tester) async {
      await pumpWidgetInApp(
        tester,
        const CheckSuccess(semanticLabel: 'Booking confirmed'),
      );
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Booking confirmed'), findsOneWidget);
    });

    testWidgets('CheckSuccess is finished at once with animations off', (
      tester,
    ) async {
      await pumpWidgetInApp(
        tester,
        const CheckSuccess(),
        disableAnimations: true,
      );
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('badges, prices, avatars', () {
    testWidgets('StatusBadge shows icon and text', (tester) async {
      await pumpWidgetInApp(
        tester,
        const Wrap(
          children: [
            StatusBadge.verified(),
            StatusBadge.pending(),
            StatusBadge.notVerified(),
          ],
        ),
      );
      for (final (label, icon) in [
        ('Verified', Icons.verified_rounded),
        ('Pending', Icons.schedule_rounded),
        ('Not verified', Icons.gpp_maybe_outlined),
      ]) {
        expect(find.text(label), findsOneWidget);
        expect(find.byIcon(icon), findsOneWidget);
      }
    });

    testWidgets('PriceTag says Free or the price in rupees', (tester) async {
      await pumpWidgetInApp(
        tester,
        const Wrap(
          children: [
            PriceTag(amount: 0),
            PriceTag(amount: null),
            PriceTag(amount: 125000),
          ],
        ),
      );
      expect(find.text('Free'), findsNWidgets(2));
      expect(find.text('Rs 1,25,000'), findsOneWidget);
      expect(find.bySemanticsLabel('Price Rs 1,25,000'), findsOneWidget);
    });

    testWidgets('AvatarStack shows +N and one sentence', (tester) async {
      await pumpWidgetInApp(
        tester,
        const Row(
          children: [
            AvatarStack(
              people: [
                (name: 'Aarav', photoUrl: null),
                (name: 'Bibek', photoUrl: 'https://x/b.jpg'),
                (name: 'Sita', photoUrl: null),
                (name: 'Maya', photoUrl: null),
                (name: 'Ram', photoUrl: null),
              ],
              total: 12,
            ),
          ],
        ),
      );
      expect(find.text('+8'), findsOneWidget);
      expect(
        find.bySemanticsLabel('12 people joined: Aarav, Bibek and 10 others'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('photo:https://x/b.jpg')), findsOne);
    });
  });

  group('cards', () {
    testWidgets('ProfileCard shows the design content', (tester) async {
      var opened = 0;
      await pumpWidgetInApp(
        tester,
        SizedBox(
          height: 560,
          child: ProfileCard(
            name: 'Maya Chen',
            age: 26,
            intention: Intention.friends,
            photoUrl: '/uploads/maya.jpg',
            area: 'Lalitpur',
            distanceLabel: 'Within 5 km',
            sharedInterests: const ['Hiking'],
            otherInterests: const ['Music'],
            reason: 'You both like hiking.',
            onTap: () => opened++,
          ),
        ),
        scroll: false,
      );
      expect(find.text('Maya Chen, 26'), findsOneWidget);
      expect(find.text('Lalitpur · Within 5 km'), findsOneWidget);
      expect(find.bySemanticsLabel('Looking for friends'), findsOneWidget);
      expect(find.bySemanticsLabel('Hiking, in common'), findsOneWidget);
      expect(find.text('You both like hiking.'), findsOneWidget);
      expect(find.byKey(const ValueKey('photo:/uploads/maya.jpg')), findsOne);
      await tester.tap(find.text('Maya Chen, 26'));
      expect(opened, 1);
    });

    testWidgets('ProfileCard without a photo shows the initial', (
      tester,
    ) async {
      await pumpWidgetInApp(
        tester,
        const ProfileCard(name: 'Aarav', age: 29, intention: Intention.dating),
      );
      expect(find.text('A'), findsOneWidget);
      expect(find.bySemanticsLabel('No photo of Aarav'), findsOneWidget);
    });

    testWidgets('ActivityCard shows price, date, place and opens', (
      tester,
    ) async {
      var opened = 0;
      await pumpWidgetInApp(
        tester,
        ActivityCard(
          title: 'Sunset trails',
          dateLabel: 'Sat 14 Dec · 4:30 PM',
          place: 'Shivapuri',
          price: 0,
          participants: const [(name: 'Aarav', photoUrl: null)],
          onTap: () => opened++,
        ),
      );
      expect(find.text('Free'), findsOneWidget);
      expect(find.text('Sat 14 Dec · 4:30 PM'), findsOneWidget);
      expect(find.bySemanticsLabel('1 person joined: Aarav'), findsOneWidget);
      await tester.tap(find.text('Sunset trails'));
      expect(opened, 1);
    });

    testWidgets('SectionHeader is a heading with a link', (tester) async {
      var opened = 0;
      await pumpWidgetInApp(
        tester,
        SectionHeader(
          title: 'Activities',
          actionLabel: 'See all',
          onAction: () => opened++,
        ),
      );
      expect(
        tester.getSemantics(find.text('Activities')),
        isSemantics(isHeader: true),
      );
      await tester.tap(find.text('See all'));
      expect(opened, 1);
    });
  });

  testWidgets('safety sheet returns the picked action', (tester) async {
    String? picked;
    await pumpWidgetInApp(
      tester,
      Builder(
        builder: (context) => BhetButton(
          label: 'Open',
          onPressed: () async {
            picked = await showSafetyBottomSheet<String>(
              context,
              title: 'Safety with Maya',
              options: const [
                SafetySheetOption(
                  value: 'block',
                  icon: Icons.block_rounded,
                  title: 'Block',
                  danger: true,
                ),
                SafetySheetOption(
                  value: 'tips',
                  icon: Icons.health_and_safety_outlined,
                  title: 'Safety tips',
                ),
              ],
            );
          },
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Safety with Maya'), findsOneWidget);
    final scheme = AppTheme.light().colorScheme;
    expect(tester.widget<Text>(find.text('Block')).style?.color, scheme.error);
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    expect(picked, 'block');
  });

  testWidgets('BhetBottomNav selects tabs and the centre action', (
    tester,
  ) async {
    final selected = <int>[];
    var centre = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          bottomNavigationBar: BhetBottomNav(
            currentIndex: 0,
            onSelected: selected.add,
            centerAction: BhetNavAction(
              icon: Icons.add,
              label: 'Plan something',
              onPressed: () => centre++,
            ),
            items: const [
              BhetNavItem(
                icon: Icons.explore_outlined,
                activeIcon: Icons.explore,
                label: 'Discover',
              ),
              BhetNavItem(
                icon: Icons.local_activity_outlined,
                activeIcon: Icons.local_activity,
                label: 'Activities',
              ),
              BhetNavItem(
                icon: Icons.chat_bubble_outline,
                activeIcon: Icons.chat_bubble,
                label: 'Chats',
                badgeCount: 3,
              ),
              BhetNavItem(
                icon: Icons.person_outline,
                activeIcon: Icons.person,
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Discover, tab 1 of 4')),
      isSemantics(isSelected: true, isButton: true),
    );
    expect(find.bySemanticsLabel('Chats, tab 3 of 4, 3 unread'), findsOne);
    // Selected tab: filled icon; others: outlined.
    expect(find.byIcon(Icons.explore), findsOneWidget);
    expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);
    await tester.tap(find.text('Chats'));
    await tester.tap(find.bySemanticsLabel('Plan something'));
    expect(selected, [2]);
    expect(centre, 1);
    for (final label in ['Discover', 'Activities', 'Chats', 'Profile']) {
      expect(
        tester.getSize(find.text(label)).height,
        lessThan(tester.getSize(find.byType(BhetBottomNav)).height),
      );
    }
  });

  testWidgets('EntryPage: heading title, subtitle, header and back', (
    tester,
  ) async {
    var back = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: EntryPage(
          title: 'Create your account',
          subtitle: 'It takes a minute.',
          header: const StepProgress(current: 2, total: 3),
          onBack: () => back++,
          children: const [Text('form')],
        ),
      ),
    );
    expect(
      tester.getSemantics(find.text('Create your account')),
      isSemantics(isHeader: true),
    );
    expect(find.text('It takes a minute.'), findsOneWidget);
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(find.text('form'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    expect(back, 1);
  });

  testWidgets('BhetWordmark is read as the app name', (tester) async {
    await pumpWidgetInApp(tester, const BhetWordmark(size: 80));
    expect(find.bySemanticsLabel('BHET'), findsOneWidget);
    expect(find.byType(BhetLogo), findsOneWidget);
  });

  group('component gallery', () {
    Future<void> scrollToEnd(WidgetTester tester) async {
      final list = find.byKey(const ValueKey('gallery-list'));
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      for (var i = 0; i < 200; i++) {
        await tester.drag(list, const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 50));
        if (position.pixels >= position.maxScrollExtent) return;
      }
      fail('The gallery never reached its end');
    }

    for (final (name, size) in [
      ('small phone (360 x 640)', const Size(360, 640)),
      ('large phone (412 x 915)', const Size(412, 915)),
    ]) {
      for (final dark in [false, true]) {
        testWidgets('renders every widget at 200% text on a $name, '
            '${dark ? 'dark' : 'light'}', (tester) async {
          tester.view.physicalSize = size * 3;
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: AppTheme.light(),
                home: ComponentGalleryScreen(
                  initialDark: dark,
                  initialScale: 2,
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 300));
          // Any overflow while scrolling fails the test.
          await scrollToEnd(tester);
          expect(find.text('Profile'), findsOneWidget);
        });
      }
    }

    testWidgets('the safety sheet demo opens from the gallery', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light(),
            // Stills the shimmer so scrolling can settle.
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: const ComponentGalleryScreen(),
          ),
        ),
      );
      final open = find.text('Open safety sheet');
      await tester.scrollUntilVisible(
        open,
        400,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('gallery-list')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(open);
      // Animations are off, so the page settles (no shimmer running).
      await tester.pumpAndSettle();
      await tester.tap(find.text('Report'));
      await tester.pumpAndSettle();
      expect(find.text('Picked: report'), findsOneWidget);
    });
  });
}
