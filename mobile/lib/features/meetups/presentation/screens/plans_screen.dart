import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../notifications/presentation/widgets/notification_prompt.dart';
import '../../data/models/meetup_models.dart';
import '../../providers/meetups_providers.dart';
import '../widgets/meetup_widgets.dart';
import '../../../activities/presentation/widgets/activity_widgets.dart';

/// Plans (in the Activities tab): open meetup plans, soonest first. Plans are made from a chat.
/// Accepted plans that have started ask for a safety check-in at the top.
class PlansScreen extends ConsumerWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(myMeetupsProvider);
    Future<void> refresh() => ref.refresh(myMeetupsProvider.future);
    return Scaffold(
      appBar: AppBar(
        title: const Text(S.tabPlans),
        // The Activities tab's switcher: Explore, Bookings, Plans.
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(56),
          child: Padding(
            padding: EdgeInsets.fromLTRB(Spacing.lg, 0, Spacing.lg, Spacing.sm),
            child: ActivitiesTabSwitcher(current: 2),
          ),
        ),
        actions: [
          IconButton(
            tooltip: S.safetyCenter,
            icon: const Icon(Icons.health_and_safety_outlined),
            onPressed: () => context.push(AppRoutes.safetyCenter),
          ),
        ],
      ),
      body: plans.when(
        skipLoadingOnRefresh: true,
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(myMeetupsProvider),
        ),
        data: (list) => RefreshIndicator(
          onRefresh: refresh,
          child: list.isEmpty
              ? LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: EmptyView(
                        icon: Icons.event_outlined,
                        title: S.noPlans,
                        message: S.noPlansBody,
                        actionLabel: S.tabConnections,
                        onAction: () => context.go(AppRoutes.connections),
                      ),
                    ),
                  ),
                )
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(Spacing.sm),
                  children: [
                    const NotificationPrompt(),
                    for (final plan in list)
                      if (plan.status == MeetupStatus.accepted &&
                          plan.can(MeetupAction.complete))
                        _CheckinCard(meetup: plan),
                    for (final plan in list)
                      MeetupCard(
                        meetup: plan,
                        onTap: () => context.push(AppRoutes.meetup(plan.id)),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// "Are you safe?" for a meetup that has started.
class _CheckinCard extends StatelessWidget {
  const _CheckinCard({required this.meetup});

  final Meetup meetup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.secondaryContainer,
      margin: const EdgeInsets.only(bottom: Spacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(Spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.health_and_safety_outlined,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Text(
                    S.checkinDueFor(meetup.venue.name),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(
                onPressed: () => context.push(AppRoutes.checkin(meetup.id)),
                child: Semantics(
                  label: S.checkinFor(meetup.venue.name),
                  excludeSemantics: true,
                  child: const Text(S.checkIn),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
