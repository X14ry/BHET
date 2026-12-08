import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/loading_skeleton.dart';
import '../../../../core/widgets/notification_tile.dart';
import '../../../../core/widgets/page_header.dart';
import '../../../../core/widgets/section_header.dart';
import '../../data/models/app_notification.dart';
import '../../providers/notification_feed_providers.dart';

/// Notifications (Figma "Notifications"): newest first, grouped into Today
/// and Earlier, with an icon per kind and a pink dot while unread. A tap
/// marks it read and opens the chat, plan or check-in. "Mark all read" and
/// the notification settings are in the top bar.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  static IconData iconFor(AppNotificationType type) => switch (type) {
    AppNotificationType.chatMessage => Icons.chat_bubble_outline_rounded,
    AppNotificationType.newConnection => Icons.favorite_border_rounded,
    AppNotificationType.meetup => Icons.event_outlined,
    AppNotificationType.safetyCheckin => Icons.health_and_safety_outlined,
    AppNotificationType.bookingCancelled => Icons.event_busy_outlined,
    AppNotificationType.other => Icons.notifications_none_rounded,
  };

  static String timeLabel(DateTime at, {DateTime? now}) {
    final local = at.toLocal();
    final today = DateUtils.dateOnly((now ?? DateTime.now()).toLocal());
    return DateUtils.isSameDay(local, today)
        ? DateFormat.jm().format(local)
        : DateFormat.MMMd().add_jm().format(local);
  }

  void _open(BuildContext context, WidgetRef ref, AppNotification item) {
    ref.read(notificationFeedProvider.notifier).markRead(item);
    final route = item.route;
    if (route == null) return;
    if (AppRoutes.isInTabs(route)) {
      context.go(route);
    } else {
      context.push(route);
    }
  }

  Future<void> _markAll(BuildContext context, WidgetRef ref) async {
    final ok = await ref.read(notificationFeedProvider.notifier).markAllRead();
    if (!ok && context.mounted) showAppSnackBar(context, S.unknownError);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(notificationFeedProvider);
    final unread = feed.value?.unreadCount ?? 0;
    Future<void> reload() =>
        ref.read(notificationFeedProvider.notifier).reload();

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: () => _markAll(context, ref),
              child: const Text(S.markAllRead),
            ),
          IconButton(
            tooltip: S.notificationSettings,
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => context.push(AppRoutes.notificationSettings),
          ),
          const SizedBox(width: Spacing.xs),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: reload,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  Spacing.lg,
                  Spacing.sm,
                  Spacing.lg,
                  Spacing.sm,
                ),
                sliver: SliverToBoxAdapter(
                  child: PageHeader(
                    eyebrow: S.notificationsEyebrow,
                    title: S.notifications,
                  ),
                ),
              ),
              ...feed.when(
                skipLoadingOnRefresh: true,
                skipLoadingOnReload: true,
                loading: () => [
                  SliverToBoxAdapter(child: LoadingSkeleton.list(rows: 5)),
                ],
                error: (error, _) => [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: ErrorState.from(error, onRetry: reload),
                  ),
                ],
                data: (data) => data.items.isEmpty
                    ? [
                        const SliverFillRemaining(
                          hasScrollBody: false,
                          child: EmptyState(
                            icon: Icons.notifications_none_rounded,
                            title: S.noNotifications,
                            message: S.noNotificationsBody,
                          ),
                        ),
                      ]
                    : _groups(context, ref, data.items),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: Spacing.xl)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _groups(
    BuildContext context,
    WidgetRef ref,
    List<AppNotification> items,
  ) {
    final now = DateTime.now();
    final today = [
      for (final n in items)
        if (DateUtils.isSameDay(n.createdAt.toLocal(), now)) n,
    ];
    final earlier = [
      for (final n in items)
        if (!DateUtils.isSameDay(n.createdAt.toLocal(), now)) n,
    ];
    Widget group(String title, List<AppNotification> list) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
      sliver: SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(title: title),
            BhetCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < list.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 72),
                    NotificationTile(
                      key: ValueKey('notification-${list[i].id}'),
                      icon: iconFor(list[i].type),
                      title: list[i].title,
                      body: list[i].body,
                      timeLabel: timeLabel(list[i].createdAt, now: now),
                      unread: !list[i].read,
                      onTap: () => _open(context, ref, list[i]),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return [
      if (today.isNotEmpty) group(S.today, today),
      if (earlier.isNotEmpty) group(S.earlier, earlier),
    ];
  }
}
