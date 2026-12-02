import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/realtime/realtime_client.dart';
import '../../../../core/realtime/realtime_providers.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/chat_bubble.dart';
import '../../../../core/widgets/chat_composer.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/photo_hero.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../../core/widgets/tip_card.dart';
import '../../../connections/data/models/connection_models.dart';
import '../../../connections/providers/connections_providers.dart';
import '../../../meetups/data/models/meetup_models.dart';
import '../../../meetups/presentation/widgets/meetup_widgets.dart';
import '../../../meetups/providers/meetups_providers.dart';
import '../../../safety/data/models/safety_models.dart';
import '../../../safety/presentation/widgets/safety_sheet.dart';
import '../../providers/chat_controller.dart';

/// One chat (Figma "Chat with Maya"): their photo and name in the bar (tap
/// for the profile), Plan and the safety shield; a safety tip at the start
/// of the conversation; grouped bubbles with day dividers; the open plan;
/// typing; and the composer with conversation starters until you have
/// said something.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.connectionId});

  final int connectionId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  bool _canSend = false;

  int get _id => widget.connectionId;

  @override
  void initState() {
    super.initState();
    _input.addListener(() {
      final canSend = _input.text.trim().isNotEmpty;
      if (canSend != _canSend) setState(() => _canSend = canSend);
    });
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    ref.read(chatControllerProvider(_id).notifier).send(text);
  }

  /// A starter fills the field, so it can still be edited before sending.
  void _useStarter(String text) {
    _input.text = text;
    _input.selection = TextSelection.collapsed(offset: text.length);
  }

  void _leave() {
    if (mounted) context.go(AppRoutes.connections);
  }

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(chatControllerProvider(_id));
    final detail = ref.watch(connectionDetailProvider(_id)).value;
    final online =
        ref.watch(realtimeStatusProvider).value == RealtimeStatus.connected;
    final name = detail?.otherUser.displayName ?? '';
    final ended = chat.value?.ended ?? false;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: detail == null
            ? const SizedBox.shrink()
            : _TitleButton(
                detail: detail,
                onTap: () => context.push(AppRoutes.connectionProfile(_id)),
              ),
        actions: [
          if (!ended)
            IconButton(
              tooltip: S.planMeetup,
              icon: const Icon(Icons.event_outlined),
              onPressed: () => context.push(AppRoutes.planMeetup(_id)),
            ),
          if (detail != null && !ended)
            SafetyShieldButton(
              target: SafetyTarget(
                userId: detail.otherUser.userId,
                displayName: name,
                connectionId: _id,
              ),
              afterEnded: _leave,
            ),
          const SizedBox(width: Spacing.xs),
        ],
      ),
      body: chat.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(chatControllerProvider(_id)),
        ),
        data: (state) {
          final starters = detail?.icebreakers ?? const <Icebreaker>[];
          // Starters help to break the ice: they go once I have written.
          final showStarters =
              !state.ended &&
              state.pending.isEmpty &&
              !state.messages.any((m) => m.senderId == state.myId);
          return LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                // Banners and the plan bar never take more than a third of
                // the screen (large text sizes), so the messages always have
                // room.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * 0.35,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        if (!online && !state.ended)
                          const Padding(
                            padding: EdgeInsets.fromLTRB(
                              Spacing.md,
                              Spacing.sm,
                              Spacing.md,
                              0,
                            ),
                            child: StatusBanner(
                              kind: StatusKind.info,
                              message: S.connecting,
                            ),
                          ),
                        if (state.ended)
                          Padding(
                            padding: const EdgeInsets.all(Spacing.md),
                            child: StatusBanner(
                              kind: StatusKind.warning,
                              message: chatEndedMessage(state.endedReason!),
                            ),
                          ),
                        if (!state.ended) _OpenPlan(connectionId: _id),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _MessageList(
                    state: state,
                    otherName: name,
                    connectionId: _id,
                    hasStarters: showStarters && starters.isNotEmpty,
                  ),
                ),
                if (state.otherTyping && name.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.md,
                      0,
                      Spacing.md,
                      Spacing.sm,
                    ),
                    child: TypingIndicator(name: name),
                  ),
                if (!state.ended)
                  ChatComposer(
                    controller: _input,
                    canSend: _canSend,
                    onSend: _send,
                    onChanged: (_) =>
                        ref.read(chatControllerProvider(_id).notifier).typing(),
                    suggestions: showStarters
                        ? [for (final s in starters) s.text]
                        : const [],
                    onSuggestion: _useStarter,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Their photo and "Chat with Maya"; one button that opens the profile.
class _TitleButton extends StatelessWidget {
  const _TitleButton({required this.detail, required this.onTap});

  final ConnectionDetail detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final other = detail.otherUser;
    return Semantics(
      button: true,
      label: '${S.viewProfile}: ${other.displayName}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.buttonAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
            child: Row(
              children: [
                PhotoHero(
                  tag: HeroTags.chatPhoto(detail.id),
                  child: UserAvatar(
                    name: other.displayName,
                    photoUrl: other.photoUrl,
                    radius: 18,
                  ),
                ),
                const SizedBox(width: Spacing.sm + 2),
                Flexible(
                  // "Chat with Maya" (first name, as in the design); the
                  // spoken label above has the full name.
                  child: Text(
                    S.chatWith(other.displayName.split(' ').first),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The plan of this chat that is still open, if any: a teal card one tap
/// away from the full plan.
class _OpenPlan extends ConsumerWidget {
  const _OpenPlan({required this.connectionId});

  final int connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(connectionMeetupsProvider(connectionId)).value;
    final open = plans?.where((p) => p.status.isOpen).firstOrNull;
    if (open == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final ink = theme.colorScheme.onSecondaryContainer;
    final hint = open.awaitingMyAnswer
        ? S.theyProposed
        : (open.status == MeetupStatus.proposed
              ? S.waitingForAnswer
              : open.status.label);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Spacing.md, Spacing.sm, Spacing.md, 0),
      child: Material(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: Radii.cardAll,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(AppRoutes.meetup(open.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.md,
              vertical: Spacing.sm + 2,
            ),
            child: Row(
              children: [
                Icon(venueIcon(open.venue.category), color: ink),
                const SizedBox(width: Spacing.sm + 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${open.venue.name} · ${meetupTime(open.scheduledAt)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(color: ink),
                      ),
                      Text(hint, style: TextStyle(color: ink)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: ink),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A message or a not-yet-confirmed one, in time order, before it is drawn.
class _Line {
  const _Line({required this.mine, required this.at, required this.build});

  final bool mine;
  final DateTime at;
  final Widget Function(BubblePosition position) build;
}

/// Messages from the same person less than this apart form one run.
const _runGap = Duration(minutes: 5);

bool _sameDay(DateTime a, DateTime b) =>
    DateUtils.isSameDay(a.toLocal(), b.toLocal());

bool _joins(_Line a, _Line b) =>
    a.mine == b.mine &&
    _sameDay(a.at, b.at) &&
    b.at.difference(a.at).abs() < _runGap;

String _clock(DateTime at) => DateFormat.jm().format(at.toLocal());

class _MessageList extends ConsumerWidget {
  const _MessageList({
    required this.state,
    required this.otherName,
    required this.connectionId,
    required this.hasStarters,
  });

  final ChatState state;
  final String otherName;
  final int connectionId;

  /// Starters are offered under the list (in the composer).
  final bool hasStarters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(chatControllerProvider(connectionId).notifier);
    final tip = TipCard(
      label: S.safetyTipEyebrow,
      message: S.chatSafetyTip,
      actionLabel: S.safetyTips,
      onAction: () => context.push(AppRoutes.safetyCenter),
    );
    const padding = EdgeInsets.symmetric(
      horizontal: Spacing.md,
      vertical: Spacing.sm,
    );

    if (state.isEmpty) {
      return ListView(
        padding: padding,
        children: [
          tip,
          if (hasStarters) ...[
            const SizedBox(height: Spacing.lg),
            Text(
              S.chatEmpty,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      );
    }

    final seenId = state.seenMessageId;
    final lines = <_Line>[
      for (final m in state.messages)
        _Line(
          mine: m.senderId == state.myId,
          at: m.createdAt,
          build: (position) => ChatBubble(
            key: ValueKey('m-${m.id}'),
            text: m.body,
            isMine: m.senderId == state.myId,
            senderName: otherName,
            time: _clock(m.createdAt),
            position: position,
            status: m.senderId != state.myId
                ? null
                : (m.id == seenId ? BubbleStatus.seen : BubbleStatus.sent),
          ),
        ),
      for (final p in state.pending)
        _Line(
          mine: true,
          at: p.createdAt,
          build: (position) {
            final failed = p.status == PendingStatus.failed;
            return ChatBubble(
              key: ValueKey('p-${p.clientId}'),
              text: p.body,
              isMine: true,
              senderName: otherName,
              time: _clock(p.createdAt),
              position: position,
              status: failed ? BubbleStatus.failed : BubbleStatus.sending,
              errorText: p.error,
              onRetry: () => controller.retry(p.clientId),
              actions: failed
                  ? [
                      TextButton.icon(
                        onPressed: () => controller.retry(p.clientId),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text(S.retry),
                      ),
                      TextButton(
                        onPressed: () => controller.discard(p.clientId),
                        child: const Text(S.discard),
                      ),
                    ]
                  : const [],
            );
          },
        ),
    ];

    // Oldest first: the start of the chat (or the button for older
    // messages), then each day's divider and its runs of bubbles.
    final items = <Widget>[
      if (state.hasOlder)
        Center(
          child: Padding(
            padding: const EdgeInsets.all(Spacing.sm),
            child: state.loadingOlder
                ? const CircularProgressIndicator()
                : TextButton.icon(
                    onPressed: controller.loadOlder,
                    icon: const Icon(Icons.history_rounded),
                    label: const Text(S.loadOlder),
                  ),
          ),
        )
      else
        Padding(
          padding: const EdgeInsets.only(bottom: Spacing.xs),
          child: tip,
        ),
    ];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final before = i > 0 ? lines[i - 1] : null;
      final after = i + 1 < lines.length ? lines[i + 1] : null;
      if (before == null || !_sameDay(before.at, line.at)) {
        items.add(
          ChatDayDivider(
            key: ValueKey('day-${DateUtils.dateOnly(line.at.toLocal())}'),
            label: ChatDayDivider.labelFor(context, line.at),
          ),
        );
      }
      final joinsAbove = before != null && _joins(before, line);
      final joinsBelow = after != null && _joins(line, after);
      items.add(
        line.build(switch ((joinsAbove, joinsBelow)) {
          (false, false) => BubblePosition.single,
          (false, true) => BubblePosition.first,
          (true, true) => BubblePosition.middle,
          (true, false) => BubblePosition.last,
        }),
      );
    }

    // Newest at the bottom: the list is reversed, so index 0 is the newest.
    return ListView.builder(
      reverse: true,
      padding: padding,
      itemCount: items.length,
      itemBuilder: (context, index) => items[items.length - 1 - index],
    );
  }
}
