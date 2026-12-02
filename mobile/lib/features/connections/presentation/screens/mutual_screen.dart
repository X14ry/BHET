import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/intention_badge.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../profile/providers/profile_providers.dart';
import '../../data/models/connection_models.dart';
import '../../providers/connections_providers.dart';
import '../widgets/connection_widgets.dart';

/// "It's mutual!" after both people liked each other (Figma "Go together."):
/// both photos joined by a pink heart, shared interests and conversation
/// starters, then "Say hello" or "Keep discovering". Uses the connection
/// from the like response, or loads it by id.
class MutualScreen extends ConsumerWidget {
  const MutualScreen({super.key, required this.connectionId, this.connection});

  final int connectionId;
  final ConnectionDetail? connection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meControllerProvider).value;
    final given = connection;
    final detail = given != null
        ? AsyncData(given)
        : ref.watch(connectionDetailProvider(connectionId));
    return Scaffold(
      appBar: AppBar(
        leading: CloseButton(onPressed: () => context.go(AppRoutes.discover)),
      ),
      body: detail.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(connectionDetailProvider(connectionId)),
        ),
        data: (detail) {
          final other = detail.otherUser;
          final theme = Theme.of(context);
          return FormPage(
            children: [
              const SizedBox(height: Spacing.md),
              Center(
                child: _MatchedPair(
                  me: (
                    name: me?.displayName ?? S.you,
                    photoUrl: me?.photos.firstOrNull?.url,
                  ),
                  other: (name: other.displayName, photoUrl: other.photoUrl),
                ),
              ),
              const SizedBox(height: Spacing.lg),
              Text(
                S.itsMutual,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: Spacing.xs),
              Semantics(
                header: true,
                liveRegion: true,
                label: '${S.itsMutual} ${S.goTogether}',
                excludeSemantics: true,
                child: Text(
                  S.goTogether,
                  style: theme.textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                S.mutualBody(other.displayName),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Center(child: IntentionBadge(intention: detail.intention)),
              const SizedBox(height: Spacing.lg),
              SharedInterestChips(detail: detail),
              const SizedBox(height: Spacing.lg),
              IcebreakerList(icebreakers: detail.icebreakers),
              const SizedBox(height: Spacing.lg),
              BhetButton.primary(
                label: S.sayHelloAction,
                icon: Icons.waving_hand_rounded,
                onPressed: () =>
                    context.go(AppRoutes.connectionDetail(detail.id)),
              ),
              const SizedBox(height: Spacing.sm + 4),
              BhetButton.outline(
                label: S.keepDiscovering,
                onPressed: () => context.go(AppRoutes.discover),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Two overlapping round photos (yours and theirs) with a pink heart where
/// they meet. Read as "Asha and Sita".
class _MatchedPair extends StatelessWidget {
  const _MatchedPair({required this.me, required this.other});

  final ({String name, String? photoUrl}) me;
  final ({String name, String? photoUrl}) other;

  static const _radius = 52.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget ringed(({String name, String? photoUrl}) person) => Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        shape: BoxShape.circle,
        boxShadow: Shadows.card,
      ),
      child: UserAvatar(
        name: person.name,
        photoUrl: person.photoUrl,
        radius: _radius,
      ),
    );
    const diameter = (_radius + 3) * 2;
    return Semantics(
      container: true,
      label: '${me.name} and ${other.name}',
      excludeSemantics: true,
      child: SizedBox(
        width: diameter * 2 - 24,
        height: diameter,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(left: 0, child: ringed(me)),
            Positioned(right: 0, child: ringed(other)),
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
                border: Border.all(
                  color: scheme.surfaceContainerLowest,
                  width: 3,
                ),
              ),
              child: Icon(
                Icons.favorite_rounded,
                color: scheme.onPrimary,
                size: 22,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
