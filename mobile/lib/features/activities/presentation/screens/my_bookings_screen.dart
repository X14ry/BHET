import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/activity_art.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/loading_skeleton.dart';
import '../../../../core/widgets/page_header.dart';
import '../../../../core/widgets/price_tag.dart';
import '../../../../core/widgets/section_header.dart';
import '../../data/models/activity_models.dart';
import '../../providers/activities_providers.dart';
import '../widgets/activity_widgets.dart';

/// Bookings: upcoming places first, then past and cancelled ones. A row
/// opens its receipt.
class MyBookingsScreen extends ConsumerWidget {
  const MyBookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(myBookingsProvider);
    Future<void> refresh() => ref.refresh(myBookingsProvider.future);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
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
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            Spacing.lg,
            0,
            Spacing.lg,
            Spacing.xl,
          ),
          children: [
            const PageHeader(
              eyebrow: S.activitiesEyebrow,
              title: S.myBookingsTitle,
            ),
            const SizedBox(height: Spacing.md),
            const ActivitiesTabSwitcher(current: 1),
            ...bookings.when(
              skipLoadingOnRefresh: true,
              loading: () => [LoadingSkeleton.list(rows: 3, square: true)],
              error: (error, _) => [ErrorState.from(error, onRetry: refresh)],
              data: (items) {
                if (items.isEmpty) {
                  return [
                    EmptyState(
                      icon: Icons.confirmation_number_outlined,
                      title: S.noBookings,
                      message: S.noBookingsBody,
                      primaryLabel: S.exploreSegment,
                      onPrimary: () => context.go(AppRoutes.activities),
                    ),
                  ];
                }
                final upcoming = [
                  for (final b in items.reversed)
                    if (b.isUpcoming) b,
                ];
                final past = [
                  for (final b in items)
                    if (!b.isUpcoming) b,
                ];
                return [
                  if (upcoming.isNotEmpty) ...[
                    const SectionHeader(title: S.upcoming),
                    for (final b in upcoming) _BookingTile(booking: b),
                  ],
                  if (past.isNotEmpty) ...[
                    const SectionHeader(title: S.past),
                    for (final b in past) _BookingTile(booking: b),
                  ],
                ];
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BookingTile extends StatelessWidget {
  const _BookingTile({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: BhetCard(
        onTap: () => context.push(AppRoutes.booking(booking.id)),
        padding: const EdgeInsets.all(Spacing.sm + 4),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: Radii.inputAll,
              child: SizedBox.square(
                dimension: 56,
                child: ActivityArt(
                  kind: booking.category.apiValue,
                  iconSize: 26,
                ),
              ),
            ),
            const SizedBox(width: Spacing.sm + 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    booking.activityTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    sessionLabel(booking.startsAt),
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: Spacing.xs),
                  Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      BookingStatusBadge(status: booking.status),
                      PriceTag(amount: booking.amountNpr),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}
