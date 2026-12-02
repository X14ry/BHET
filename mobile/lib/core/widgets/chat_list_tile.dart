import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/spacing.dart';
import 'network_photo.dart';
import 'photo_hero.dart';

/// A row in the Chats list: avatar, name (with an optional [badge] such as
/// the intention), last message, time and a pink unread count. Unread rows
/// are also bold, so the state isn't colour only. Read as one button:
/// "Maya Chen, Friends, 2 unread messages, last message: See you there!,
/// 10:42".
class ChatListTile extends StatelessWidget {
  const ChatListTile({
    super.key,
    required this.name,
    required this.lastMessage,
    required this.onTap,
    this.photoUrl,
    this.timeLabel,
    this.unread = 0,
    this.trailing,
    this.badge,
    this.badgeLabel,
    this.heroTag,
  });

  final String name;

  /// Preview text, or a hint such as "Say hi to Maya".
  final String lastMessage;
  final VoidCallback onTap;
  final String? photoUrl;
  final String? timeLabel;
  final int unread;

  /// An extra widget under the time (for example a "Plan" badge).
  final Widget? trailing;

  /// Shown after the name, such as an [IntentionBadge]; [badgeLabel] is
  /// what screen readers hear for it.
  final Widget? badge;
  final String? badgeLabel;

  /// When set, the avatar flies to the chat it opens ([PhotoHero]).
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasUnread = unread > 0;
    final spoken = [
      name,
      ?badgeLabel,
      if (hasUnread) S.unread(unread),
      'last message: $lastMessage',
      ?timeLabel,
    ].join(', ');

    return Semantics(
      button: true,
      label: spoken,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.md,
              vertical: Spacing.sm + 2,
            ),
            child: Row(
              children: [
                PhotoHero(
                  tag: heroTag,
                  child: UserAvatar(name: name, photoUrl: photoUrl, radius: 26),
                ),
                const SizedBox(width: Spacing.sm + 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // A Wrap, so a long name or large text moves the badge
                      // to the next line instead of squeezing the name.
                      Wrap(
                        spacing: Spacing.sm,
                        runSpacing: Spacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: hasUnread
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                          ?badge,
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        lastMessage,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: hasUnread
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                          fontWeight: hasUnread
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (timeLabel != null)
                      Text(
                        timeLabel!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: hasUnread
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    if (hasUnread) ...[
                      const SizedBox(height: Spacing.xs),
                      UnreadBadge(count: unread),
                    ],
                    ?trailing,
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pink pill with a count ("3", or "99+"). Decorative: the row it sits in
/// says "3 unread".
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: Container(
        constraints: const BoxConstraints(minWidth: 22),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: scheme.primary,
          borderRadius: Radii.pillAll,
        ),
        child: Text(
          count > 99 ? '99+' : '$count',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: scheme.onPrimary),
        ),
      ),
    );
  }
}
