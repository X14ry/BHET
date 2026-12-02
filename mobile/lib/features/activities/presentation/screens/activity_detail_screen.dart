import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/activity_art.dart';
import '../../../../core/widgets/photo_hero.dart';
import '../../../../core/widgets/avatar_stack.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/bhet_chip.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/price_tag.dart';
import '../../../../core/widgets/section_header.dart';
import '../../data/models/activity_models.dart';
import '../../providers/activities_providers.dart';
import '../widgets/activity_widgets.dart';

/// Activity detail (Figma "Sunset trails"): big artwork, title, host, the
/// next session, the place, what it is, people you know who are going, the
/// price and a pink "Book a place" button.
class ActivityDetailScreen extends ConsumerWidget {
  const ActivityDetailScreen({super.key, required this.activityId});

  final int activityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(activityDetailProvider(activityId));
    return Scaffold(
      body: activity.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => SafeArea(
          child: Column(
            children: [
              const Align(alignment: Alignment.centerLeft, child: BackButton()),
              Expanded(
                child: ErrorState.from(
                  error,
                  onRetry: () =>
                      ref.invalidate(activityDetailProvider(activityId)),
                ),
              ),
            ],
          ),
        ),
        data: (a) => _Body(activity: a),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.activity});

  final Activity activity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final a = activity;
    final next = a.nextSession;
    final canBook = a.sessions.any((s) => !s.isFull);

    Widget fact(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: Spacing.sm),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );

    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverAppBar(
                expandedHeight: 220,
                pinned: true,
                flexibleSpace: FlexibleSpaceBar(
                  background: PhotoHero(
                    tag: HeroTags.activityArt(a.id),
                    child: ActivityArt(kind: a.category.apiValue, iconSize: 88),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.lg,
                  Spacing.lg,
                  Spacing.lg,
                  Spacing.lg,
                ),
                sliver: SliverList.list(
                  children: [
                    Text(
                      a.category.label,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: Spacing.xs),
                    Semantics(
                      header: true,
                      child: Text(
                        a.title,
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: Spacing.xs),
                    Text(
                      S.hostedBy(a.hostName),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: Spacing.md),
                    Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        PriceTag(amount: a.priceNpr, large: true),
                        BhetTag(
                          label: S.durationMinutes(a.durationMinutes),
                          icon: Icons.schedule_rounded,
                        ),
                        if (a.fitsMyTime)
                          const BhetTag(
                            label: S.fitsMyTime,
                            icon: Icons.event_available_outlined,
                            highlighted: true,
                          ),
                      ],
                    ),
                    const SizedBox(height: Spacing.md),
                    BhetCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          fact(
                            Icons.calendar_today_rounded,
                            next == null
                                ? S.noUpcomingSessions
                                : '${sessionLabel(next.startsAt)} · '
                                      '${S.spotsLeft(next.spotsLeft)}',
                          ),
                          fact(
                            Icons.place_outlined,
                            '${a.venue.place}, ${a.venue.city}',
                          ),
                          if (a.venue.publicNote != null)
                            fact(
                              Icons.info_outline_rounded,
                              a.venue.publicNote!,
                            ),
                          fact(
                            Icons.groups_outlined,
                            S.goingCount(a.goingCount),
                          ),
                        ],
                      ),
                    ),
                    if (a.description != null) ...[
                      const SectionHeader(title: S.aboutActivity),
                      Text(a.description!, style: theme.textTheme.bodyLarge),
                    ],
                    const SectionHeader(title: S.whosGoing),
                    if (a.connectionsGoing.isEmpty)
                      Text(
                        S.nobodyYouKnow,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    else
                      Align(
                        alignment: Alignment.centerLeft,
                        child: AvatarStack(
                          people: [
                            for (final p in a.connectionsGoing)
                              (name: p.displayName, photoUrl: p.photoUrl),
                          ],
                          verb: 'going',
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.sm,
              Spacing.lg,
              Spacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (a.myBookingIds.isNotEmpty) ...[
                  BhetButton.outline(
                    label: S.viewMyBooking,
                    icon: Icons.confirmation_number_outlined,
                    onPressed: () =>
                        context.push(AppRoutes.booking(a.myBookingIds.first)),
                  ),
                  const SizedBox(height: Spacing.sm),
                ],
                BhetButton.primary(
                  label: a.isFree ? S.joinForFree : S.bookPlace,
                  icon: Icons.confirmation_number_outlined,
                  onPressed: canBook
                      ? () => context.push(AppRoutes.bookActivity(a.id))
                      : null,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
