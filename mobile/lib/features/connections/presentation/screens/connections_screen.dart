import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/intention_badge.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/state_views.dart';
import '../../data/models/connection_models.dart';
import '../../providers/connections_providers.dart';

/// "14:05" today, otherwise the date ("Nov 26" in the default locale).
String shortTime(DateTime time, {DateTime? now}) {
  final local = time.toLocal();
  final today = (now ?? DateTime.now()).toLocal();
  final sameDay =
      local.year == today.year &&
      local.month == today.month &&
      local.day == today.day;
  return sameDay
      ? DateFormat.Hm().format(local)
      : DateFormat.MMMd().format(local);
}

class ConnectionsScreen extends ConsumerWidget {
  const ConnectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connections = ref.watch(connectionsProvider);
    Future<void> refresh() => ref.refresh(connectionsProvider.future);
    return Scaffold(
      appBar: AppBar(title: const Text(S.tabConnections)),
      body: connections.when(
        skipLoadingOnRefresh: true,
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(connectionsProvider),
        ),
        data: (items) => RefreshIndicator(
          onRefresh: refresh,
          child: items.isEmpty
              ? LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: SizedBox(
                      height: constraints.maxHeight,
                      child: EmptyView(
                        icon: Icons.people_outline,
                        title: S.noConnections,
                        message: S.noConnectionsBody,
                        actionLabel: S.tabDiscover,
                        onAction: () => context.go(AppRoutes.discover),
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) =>
                      _ConnectionTile(connection: items[index]),
                ),
        ),
      ),
    );
  }
}

class _ConnectionTile extends StatelessWidget {
  const _ConnectionTile({required this.connection});

  final ConnectionSummary connection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final other = connection.otherUser;
    final last = connection.lastMessage;
    final preview = last?.body ?? S.sayHello;
    final unread = connection.unreadCount;
    final time = shortTime(last?.createdAt ?? connection.createdAt);
    // A custom row rather than a ListTile: at large text sizes a ListTile's
    // trailing column squeezed the name to a few pixels. Read as one item.
    return MergeSemantics(
      child: InkWell(
        onTap: () => context.go(AppRoutes.connectionDetail(connection.id)),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.md,
            vertical: Spacing.sm + 4,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UserAvatar(name: other.displayName, photoUrl: other.photoUrl),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          other.displayName,
                          style: theme.textTheme.titleMedium,
                        ),
                        IntentionBadge(intention: connection.intention),
                      ],
                    ),
                    const SizedBox(height: Spacing.xs),
                    Text(
                      preview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: unread > 0
                          ? const TextStyle(fontWeight: FontWeight.w600)
                          : null,
                    ),
                    const SizedBox(height: Spacing.xs),
                    Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(time, style: theme.textTheme.bodySmall),
                        if (unread > 0)
                          Semantics(
                            label: S.unread(unread),
                            excludeSemantics: true,
                            child: Badge(label: Text('$unread')),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
