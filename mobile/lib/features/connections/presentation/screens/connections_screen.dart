import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/photo_hero.dart';
import '../../../../core/widgets/bhet_text_field.dart';
import '../../../../core/widgets/chat_list_tile.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/intention_badge.dart';
import '../../../../core/widgets/loading_skeleton.dart';
import '../../../../core/widgets/page_header.dart';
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

/// Chats (Figma "Chats"): a pink "Your connections" line over the bold
/// title, a search bar, then one row per connection, newest first: photo,
/// name, intention badge, last message ("You: ..." when it was mine), time
/// and a pink unread count. Pull down to refresh.
///
/// The search only filters the list already loaded, by name.
class ConnectionsScreen extends ConsumerStatefulWidget {
  const ConnectionsScreen({super.key});

  @override
  ConsumerState<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends ConsumerState<ConnectionsScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connections = ref.watch(connectionsProvider);
    Future<void> refresh() => ref.refresh(connectionsProvider.future);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: connections.when(
          skipLoadingOnRefresh: true,
          loading: () => _Page(child: LoadingSkeleton.list(rows: 5)),
          error: (error, _) => _Page(
            child: ErrorState.from(
              error,
              onRetry: () => ref.invalidate(connectionsProvider),
            ),
          ),
          data: (items) {
            if (items.isEmpty) {
              return RefreshIndicator(
                onRefresh: refresh,
                child: _Page(
                  scrollable: true,
                  child: EmptyState(
                    icon: Icons.forum_outlined,
                    title: S.noConnections,
                    message: S.noConnectionsBody,
                    primaryLabel: S.tabDiscover,
                    onPrimary: () => context.go(AppRoutes.discover),
                  ),
                ),
              );
            }
            final query = _query.trim().toLowerCase();
            final shown = query.isEmpty
                ? items
                : [
                    for (final c in items)
                      if (c.otherUser.displayName.toLowerCase().contains(query))
                        c,
                  ];
            return RefreshIndicator(
              onRefresh: refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  const SliverToBoxAdapter(child: _Header()),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.md,
                      0,
                      Spacing.md,
                      Spacing.sm,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: BhetSearchField(
                        controller: _search,
                        hint: S.searchChats,
                        onChanged: (value) => setState(() => _query = value),
                      ),
                    ),
                  ),
                  if (shown.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyState(
                        icon: Icons.search_off_rounded,
                        title: S.noChatsMatch(_query.trim()),
                        message: S.noChatsMatchBody,
                      ),
                    )
                  else
                    SliverList.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, indent: 84),
                      itemBuilder: (context, index) =>
                          _ConnectionTile(connection: shown[index]),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: Spacing.lg)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.md,
        Spacing.md,
        Spacing.md,
      ),
      child: PageHeader(eyebrow: S.chatsEyebrow, title: S.chatsTitle),
    );
  }
}

/// The header above a loading, error or empty body. [scrollable] lets an
/// empty list still be pulled down to refresh.
class _Page extends StatelessWidget {
  const _Page({required this.child, this.scrollable = false});

  final Widget child;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    if (!scrollable) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Header(),
          Expanded(child: child),
        ],
      );
    }
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        const SliverToBoxAdapter(child: _Header()),
        SliverFillRemaining(hasScrollBody: false, child: child),
      ],
    );
  }
}

class _ConnectionTile extends StatelessWidget {
  const _ConnectionTile({required this.connection});

  final ConnectionSummary connection;

  @override
  Widget build(BuildContext context) {
    final other = connection.otherUser;
    final last = connection.lastMessage;
    final preview = last == null
        ? S.sayHello
        : (last.senderId == other.userId ? last.body : S.youSaid(last.body));
    return ChatListTile(
      name: other.displayName,
      photoUrl: other.photoUrl,
      lastMessage: preview,
      timeLabel: shortTime(last?.createdAt ?? connection.createdAt),
      unread: connection.unreadCount,
      badge: IntentionBadge(intention: connection.intention),
      badgeLabel: connection.intention.label,
      heroTag: HeroTags.chatPhoto(connection.id),
      onTap: () => context.go(AppRoutes.connectionDetail(connection.id)),
    );
  }
}
