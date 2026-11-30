import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/state_views.dart';
import '../../providers/discovery_providers.dart';
import '../widgets/discovery_card_view.dart';

/// One card at a time with Pass / Hide / Like. Pull down to refresh.
class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(discoveryFeedProvider);
    Future<void> refresh() =>
        ref.read(discoveryFeedProvider.notifier).refresh();

    return Scaffold(
      appBar: AppBar(
        title: const Text(S.appName),
        actions: [
          IconButton(
            tooltip: S.preferencesTitle,
            icon: const Icon(Icons.tune),
            onPressed: () => context.push(AppRoutes.editPreferences),
          ),
        ],
      ),
      body: feed.when(
        skipLoadingOnRefresh: false,
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(error, onRetry: refresh),
        data: (data) {
          final card = data.current;
          return RefreshIndicator(
            onRefresh: refresh,
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                // Always scrollable, so pull-to-refresh works on the empty state too.
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(Spacing.md),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - Spacing.md * 2,
                  ),
                  child: card == null
                      ? data.loadingMore
                            ? const LoadingView()
                            : EmptyView(
                                icon: Icons.travel_explore,
                                title: S.noOneNew,
                                message: S.noOneNewBody,
                                actionLabel: S.adjustPreferences,
                                onAction: () =>
                                    context.push(AppRoutes.editPreferences),
                              )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DiscoveryCardView(
                              key: ValueKey(card.userId),
                              card: card,
                              onOpen: () => context.push(
                                AppRoutes.discoverProfile,
                                extra: card,
                              ),
                            ),
                            const SizedBox(height: Spacing.md),
                            CardActions(card: card),
                          ],
                        ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
