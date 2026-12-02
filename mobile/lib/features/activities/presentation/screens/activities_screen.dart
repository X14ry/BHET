import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/activity_art.dart';
import '../../../../core/widgets/activity_card.dart';
import '../../../../core/widgets/photo_hero.dart';
import '../../../../core/widgets/bhet_chip.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/loading_skeleton.dart';
import '../../../../core/widgets/page_header.dart';
import '../../data/models/activity_models.dart';
import '../../providers/activities_providers.dart';
import '../widgets/activity_widgets.dart';

/// Activities (Figma "Activities"): bookable group activities at public
/// places, with category chips and "Fits my time". The top bar opens
/// "When I'm free" and the wallet.
class ActivitiesScreen extends ConsumerWidget {
  const ActivitiesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(activityFilterProvider);
    final controller = ref.read(activityFilterProvider.notifier);
    final activities = ref.watch(activitiesProvider);
    Future<void> refresh() => ref.refresh(activitiesProvider.future);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: S.whenImFree,
            icon: const Icon(Icons.event_available_outlined),
            onPressed: () => context.push(AppRoutes.availability),
          ),
          IconButton(
            tooltip: S.wallet,
            icon: const Icon(Icons.account_balance_wallet_outlined),
            onPressed: () => context.push(AppRoutes.wallet),
          ),
          const SizedBox(width: Spacing.xs),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.lg,
                0,
                Spacing.lg,
                Spacing.sm,
              ),
              sliver: SliverList.list(
                children: [
                  const PageHeader(
                    eyebrow: S.activitiesEyebrow,
                    title: S.tabActivities,
                  ),
                  const SizedBox(height: Spacing.md),
                  const ActivitiesTabSwitcher(current: 0),
                  const SizedBox(height: Spacing.sm),
                  Wrap(
                    spacing: Spacing.sm,
                    children: [
                      BhetChip(
                        label: S.fitsMyTime,
                        icon: Icons.event_available_outlined,
                        selected: filter.fitsMyTime,
                        onSelected: controller.setFitsMyTime,
                      ),
                      BhetChip(
                        label: S.allCategoriesChip,
                        selected: filter.category == null,
                        onSelected: (_) => controller.setCategory(null),
                      ),
                      for (final c in ActivityCategory.values)
                        BhetChip(
                          label: c.label,
                          selected: filter.category == c,
                          onSelected: (on) =>
                              controller.setCategory(on ? c : null),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            ...activities.when(
              skipLoadingOnRefresh: true,
              loading: () => [
                SliverToBoxAdapter(
                  child: LoadingSkeleton.list(rows: 4, square: true),
                ),
              ],
              error: (error, _) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: ErrorState.from(error, onRetry: refresh),
                ),
              ],
              data: (items) => items.isEmpty
                  ? [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: EmptyState(
                          icon: Icons.search_off_rounded,
                          title: S.noActivities,
                          message: filter.fitsMyTime
                              ? '${S.noActivitiesBody} ${S.noFreeTimeSet}'
                              : S.noActivitiesBody,
                          primaryLabel: filter.fitsMyTime ? S.whenImFree : null,
                          onPrimary: filter.fitsMyTime
                              ? () => context.push(AppRoutes.availability)
                              : null,
                        ),
                      ),
                    ]
                  : [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          Spacing.lg,
                          Spacing.sm,
                          Spacing.lg,
                          Spacing.xl,
                        ),
                        sliver: SliverList.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: Spacing.sm + 4),
                          itemBuilder: (context, i) =>
                              _ActivityTile(activity: items[i]),
                        ),
                      ),
                    ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.activity});

  final Activity activity;

  @override
  Widget build(BuildContext context) {
    final next = activity.nextSession;
    return ActivityCard(
      title: activity.title,
      dateLabel: next == null
          ? S.noUpcomingSessions
          : '${sessionLabel(next.startsAt)} · ${S.spotsLeft(next.spotsLeft)}',
      place: '${activity.venue.place}, ${activity.venue.city}',
      price: activity.priceNpr,
      participantCount: activity.goingCount,
      art: ActivityArt(kind: activity.category.apiValue, iconSize: 36),
      heroTag: HeroTags.activityArt(activity.id),
      badge: activity.fitsMyTime
          ? const BhetTag(
              label: S.fitsMyTime,
              icon: Icons.event_available_outlined,
              highlighted: true,
            )
          : null,
      onTap: () => context.push(AppRoutes.activity(activity.id)),
    );
  }
}
