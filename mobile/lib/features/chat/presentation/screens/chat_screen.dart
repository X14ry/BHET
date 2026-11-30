import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/realtime/realtime_client.dart';
import '../../../../core/realtime/realtime_providers.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/intention_badge.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../connections/data/models/connection_models.dart';
import '../../../connections/providers/connections_providers.dart';
import '../../../meetups/data/models/meetup_models.dart';
import '../../../meetups/presentation/widgets/meetup_widgets.dart';
import '../../../meetups/providers/meetups_providers.dart';
import '../../../safety/data/models/safety_models.dart';
import '../../../safety/presentation/widgets/safety_sheet.dart';
import '../../data/models/chat_models.dart';
import '../../providers/chat_controller.dart';

/// One chat: messages, the open meetup plan, typing, and the shield menu.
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
            : Semantics(
                button: true,
                label: '${S.viewProfile}: $name',
                excludeSemantics: true,
                child: InkWell(
                  onTap: () => context.push(AppRoutes.connectionProfile(_id)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(name, overflow: TextOverflow.ellipsis),
                        ),
                        const SizedBox(width: Spacing.sm),
                        Flexible(
                          child: IntentionBadge(intention: detail.intention),
                        ),
                      ],
                    ),
                  ),
                ),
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
        ],
      ),
      body: chat.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(chatControllerProvider(_id)),
        ),
        data: (state) => LayoutBuilder(
          builder: (context, constraints) => Column(
            children: [
              // Banners and the plan bar never take more than a third of the
              // screen (large text sizes), so the messages always have room.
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
                  detail: detail,
                  connectionId: _id,
                  onStarter: (text) {
                    _input.text = text;
                    _input.selection = TextSelection.collapsed(
                      offset: text.length,
                    );
                  },
                ),
              ),
              if (state.otherTyping && name.isNotEmpty)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.md,
                      vertical: Spacing.xs,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        S.typing(name),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ),
                ),
              if (!state.ended) _composer(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _composer(BuildContext context) {
    final controller = ref.read(chatControllerProvider(_id).notifier);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.md,
          Spacing.xs,
          Spacing.xs,
          Spacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 5,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                keyboardType: TextInputType.multiline,
                onChanged: (_) => controller.typing(),
                decoration: const InputDecoration(
                  hintText: S.messageHint,
                  labelText: S.messageHint,
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: Spacing.xs),
            IconButton.filled(
              tooltip: S.send,
              onPressed: _canSend ? _send : null,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}

/// The plan of this chat that is still open, if any.
class _OpenPlan extends ConsumerWidget {
  const _OpenPlan({required this.connectionId});

  final int connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(connectionMeetupsProvider(connectionId)).value;
    final open = plans?.where((p) => p.status.isOpen).firstOrNull;
    if (open == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final hint = open.awaitingMyAnswer
        ? S.theyProposed
        : (open.status == MeetupStatus.proposed
              ? S.waitingForAnswer
              : open.status.label);
    // A compact bar: the full plan is one tap away.
    return Material(
      color: theme.colorScheme.secondaryContainer,
      child: InkWell(
        onTap: () => context.push(AppRoutes.meetup(open.id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.md,
            vertical: Spacing.sm,
          ),
          child: Row(
            children: [
              Icon(
                venueIcon(open.venue.category),
                color: theme.colorScheme.onSecondaryContainer,
              ),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${open.venue.name} · ${meetupTime(open.scheduledAt)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                    Text(
                      hint,
                      style: TextStyle(
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageList extends ConsumerWidget {
  const _MessageList({
    required this.state,
    required this.detail,
    required this.connectionId,
    required this.onStarter,
  });

  final ChatState state;
  final ConnectionDetail? detail;
  final int connectionId;
  final ValueChanged<String> onStarter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(chatControllerProvider(connectionId).notifier);
    if (state.isEmpty) {
      final starters = detail?.icebreakers ?? const [];
      return ListView(
        padding: const EdgeInsets.all(Spacing.md),
        children: [
          if (!state.ended && starters.isNotEmpty) ...[
            const Text(S.chatEmpty),
            const SizedBox(height: Spacing.sm),
            for (final starter in starters)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.sm),
                child: ActionChip(
                  avatar: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: Text(starter.text, softWrap: true),
                  onPressed: state.ended ? null : () => onStarter(starter.text),
                ),
              ),
          ],
        ],
      );
    }
    final name = detail?.otherUser.displayName ?? '';
    final seenId = state.seenMessageId;
    // Newest at the bottom: the list is reversed, so index 0 is the newest.
    final items = <Widget>[
      for (final p in state.pending.reversed)
        _PendingBubble(
          key: ValueKey('p-${p.clientId}'),
          pending: p,
          onRetry: () => controller.retry(p.clientId),
          onDiscard: () => controller.discard(p.clientId),
        ),
      for (final m in state.messages.reversed)
        _MessageBubble(
          key: ValueKey('m-${m.id}'),
          message: m,
          mine: m.senderId == state.myId,
          otherName: name,
          seen: m.id == seenId,
        ),
      if (state.hasOlder)
        Center(
          child: Padding(
            padding: const EdgeInsets.all(Spacing.sm),
            child: state.loadingOlder
                ? const CircularProgressIndicator()
                : TextButton.icon(
                    onPressed: controller.loadOlder,
                    icon: const Icon(Icons.history),
                    label: const Text(S.loadOlder),
                  ),
          ),
        ),
    ];
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) => items[index],
    );
  }
}

String _clock(DateTime at) {
  final local = at.toLocal();
  final now = DateTime.now();
  final today =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  return today
      ? DateFormat.jm().format(local)
      : DateFormat.MMMd().add_jm().format(local);
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.mine,
    required this.body,
    required this.footer,
    required this.semanticLabel,
    this.error = false,
    this.actions = const [],
  });

  final bool mine;
  final String body;
  final Widget footer;
  final String semanticLabel;
  final bool error;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = error
        ? scheme.errorContainer
        : (mine ? scheme.primaryContainer : scheme.surfaceContainerHighest);
    final foreground = error
        ? scheme.onErrorContainer
        : (mine ? scheme.onPrimaryContainer : scheme.onSurface);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Semantics(
            label: semanticLabel,
            excludeSemantics: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.8,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.sm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Plain text only: never parsed as HTML or links.
                      Text(body, style: TextStyle(color: foreground)),
                      const SizedBox(height: 2),
                      DefaultTextStyle.merge(
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: foreground),
                        child: footer,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (actions.isNotEmpty) Wrap(spacing: Spacing.sm, children: actions),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.otherName,
    required this.seen,
  });

  final ChatMessage message;
  final bool mine;
  final String otherName;
  final bool seen;

  @override
  Widget build(BuildContext context) {
    final time = _clock(message.createdAt);
    final status = seen ? S.seen : S.sent;
    return _Bubble(
      mine: mine,
      body: message.body,
      semanticLabel: mine
          ? S.myMessage(message.body, time, status)
          : S.messageFrom(otherName, message.body, time),
      footer: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(time),
          if (mine && seen) ...[
            const SizedBox(width: Spacing.xs),
            const Icon(Icons.done_all, size: 14),
            const SizedBox(width: 2),
            const Text(S.seen),
          ],
        ],
      ),
    );
  }
}

class _PendingBubble extends StatelessWidget {
  const _PendingBubble({
    super.key,
    required this.pending,
    required this.onRetry,
    required this.onDiscard,
  });

  final PendingMessage pending;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final failed = pending.status == PendingStatus.failed;
    final status = failed ? S.notSent : S.sending;
    return _Bubble(
      mine: true,
      error: failed,
      body: pending.body,
      semanticLabel: S.myMessage(
        pending.body,
        _clock(pending.createdAt),
        failed ? '$status. ${pending.error ?? ''}' : status,
      ),
      footer: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(failed ? Icons.error_outline : Icons.schedule, size: 14),
          const SizedBox(width: 2),
          Flexible(
            child: Text(
              failed && pending.error != null
                  ? '$status: ${pending.error}'
                  : status,
            ),
          ),
        ],
      ),
      actions: failed
          ? [
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text(S.retry),
              ),
              TextButton(onPressed: onDiscard, child: const Text(S.discard)),
            ]
          : const [],
    );
  }
}
