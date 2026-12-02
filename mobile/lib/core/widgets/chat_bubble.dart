import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/spacing.dart';

/// Where a bubble sits in a run of messages from the same person. Runs are
/// drawn as one block: only the outer corners are fully round, and the
/// time shows under the last bubble.
enum BubblePosition { single, first, middle, last }

/// Delivery state of my own message, shown as icon + text.
enum BubbleStatus { sending, sent, seen, failed }

/// One chat message. Mine: pink, right-aligned, white text. Theirs: white
/// (with a light border), left-aligned. Screen readers hear
/// "You: See you at 5. 10:42 AM. Seen" or "Maya: See you at 5. 10:42 AM".
///
/// The time and status show under the last bubble of a run. "Seen",
/// "Sending" and "Not sent" always show, wherever the bubble is in the run.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.text,
    required this.isMine,
    required this.senderName,
    this.time,
    this.position = BubblePosition.single,
    this.status,
    this.errorText,
    this.onRetry,
    this.actions = const [],
  });

  final String text;
  final bool isMine;

  /// The other person's first name (ignored for my messages).
  final String senderName;

  /// "10:42 AM", shown under the last bubble of a run.
  final String? time;
  final BubblePosition position;

  /// Only for my messages.
  final BubbleStatus? status;

  /// Why a failed message was refused ("You are sending messages too
  /// fast"). Shown as "Not sent: ...".
  final String? errorText;

  /// Tapping a failed message sends it again.
  final VoidCallback? onRetry;

  /// Buttons under the bubble, such as Retry and Delete for a failed one.
  final List<Widget> actions;

  bool get _showMeta =>
      position == BubblePosition.single ||
      position == BubblePosition.last ||
      (isMine && status != null && status != BubbleStatus.sent);

  String? get _statusText => switch (status) {
    BubbleStatus.sending => S.sending,
    BubbleStatus.sent => S.sent,
    BubbleStatus.seen => S.seen,
    BubbleStatus.failed =>
      errorText == null ? S.notSentTapRetry : '${S.notSent}: $errorText',
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failed = status == BubbleStatus.failed;
    final background = isMine
        ? (failed ? scheme.errorContainer : scheme.primary)
        : scheme.surfaceContainerLowest;
    final foreground = isMine
        ? (failed ? scheme.onErrorContainer : scheme.onPrimary)
        : scheme.onSurface;

    const big = Radius.circular(18);
    const small = Radius.circular(6);
    final joinsAbove =
        position == BubblePosition.middle || position == BubblePosition.last;
    final joinsBelow =
        position == BubblePosition.first || position == BubblePosition.middle;
    final radius = isMine
        ? BorderRadius.only(
            topLeft: big,
            bottomLeft: big,
            topRight: joinsAbove ? small : big,
            bottomRight: joinsBelow ? small : big,
          )
        : BorderRadius.only(
            topRight: big,
            bottomRight: big,
            topLeft: joinsAbove ? small : big,
            bottomLeft: joinsBelow ? small : big,
          );

    final statusText = isMine ? _statusText : null;
    final spoken = [
      '${isMine ? S.you : senderName}: $text',
      ?time,
      ?statusText,
    ].join('. ');

    final bubble = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md - 2,
        vertical: Spacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: radius,
        border: isMine ? null : Border.all(color: scheme.outlineVariant),
      ),
      // Plain text only: never parsed as HTML or links.
      child: Text(
        text,
        style: theme.textTheme.bodyLarge?.copyWith(color: foreground),
      ),
    );

    final metaStyle = theme.textTheme.labelSmall?.copyWith(
      color: failed ? scheme.error : scheme.onSurfaceVariant,
    );
    final retry = failed ? onRetry : null;

    return Padding(
      padding: EdgeInsets.only(
        top: joinsAbove ? 2 : Spacing.sm,
        left: isMine ? Spacing.xxl : 0,
        right: isMine ? 0 : Spacing.xxl,
      ),
      child: Column(
        crossAxisAlignment: isMine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Semantics(
            label: spoken,
            button: retry != null,
            onTap: retry,
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: isMine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                GestureDetector(onTap: retry, child: bubble),
                if (_showMeta && (time != null || statusText != null))
                  Padding(
                    padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (time != null)
                          Text(
                            time!,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        if (statusText != null) ...[
                          const SizedBox(width: Spacing.xs),
                          Icon(
                            switch (status!) {
                              BubbleStatus.sending => Icons.schedule_rounded,
                              BubbleStatus.sent => Icons.done_rounded,
                              BubbleStatus.seen => Icons.done_all_rounded,
                              BubbleStatus.failed =>
                                Icons.error_outline_rounded,
                            },
                            size: 14,
                            color: metaStyle?.color,
                          ),
                          const SizedBox(width: 2),
                          Flexible(child: Text(statusText, style: metaStyle)),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (actions.isNotEmpty)
            Wrap(
              alignment: isMine ? WrapAlignment.end : WrapAlignment.start,
              spacing: Spacing.xs,
              children: actions,
            ),
        ],
      ),
    );
  }
}

/// "Today", "Yesterday" or "Wed, Nov 26" between the messages of
/// different days. A heading, so screen readers can jump between days.
class ChatDayDivider extends StatelessWidget {
  const ChatDayDivider({super.key, required this.label});

  final String label;

  /// The label for the day of [time], as seen on [now] (default: now).
  static String labelFor(BuildContext context, DateTime time, {DateTime? now}) {
    final date = DateUtils.dateOnly(time.toLocal());
    final today = DateUtils.dateOnly((now ?? DateTime.now()).toLocal());
    final days = today.difference(date).inHours / 24;
    if (days.round() == 0) return S.today;
    if (days.round() == 1) return S.yesterday;
    return MaterialLocalizations.of(context).formatMediumDate(date);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.sm + 4),
      child: Row(
        children: [
          Expanded(child: Divider(color: scheme.outlineVariant)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.sm + 4),
            child: Semantics(
              header: true,
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          Expanded(child: Divider(color: scheme.outlineVariant)),
        ],
      ),
    );
  }
}

/// "Maya is typing" in a small bubble on their side, with three dots.
/// Announced to screen readers when it appears.
class TypingIndicator extends StatelessWidget {
  const TypingIndicator({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.sm + 4,
            vertical: Spacing.xs + 2,
          ),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: Radii.pillAll,
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.more_horiz_rounded,
                  size: 18,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: Spacing.xs),
              Flexible(
                child: Text(
                  S.typing(name),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
