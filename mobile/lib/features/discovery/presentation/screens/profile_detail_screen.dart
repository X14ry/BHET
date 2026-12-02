import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_chip.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/intention_badge.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/photo_hero.dart';
import '../../../safety/data/models/safety_models.dart';
import '../../../safety/presentation/widgets/safety_sheet.dart';
import '../../data/models/discovery_models.dart';
import '../../providers/discovery_providers.dart';
import '../widgets/discovery_card_view.dart';

/// Full profile of a discovery card (Figma "Profile detail"): a large photo
/// header (swipe for more photos), name and intention, area, bio, interests
/// in common, "why you're seeing this", and Pass / Hide / Like at the
/// bottom. The shield menu sits on the photo.
class ProfileDetailScreen extends ConsumerWidget {
  const ProfileDetailScreen({super.key, required this.card});

  /// Passed from the card; null if the screen is opened without one.
  final DiscoveryCard? card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = this.card;
    if (card == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.person_search_outlined,
          title: 'Profile not available',
          message: 'Open profiles from the Discover tab.',
          primaryLabel: S.back,
          onPrimary: () => context.pop(),
        ),
      );
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final busy = ref.watch(interactionSenderProvider).isLoading;
    final place = [
      card.areaLabel,
      card.distanceBand,
    ].whereType<String>().join(' · ');
    final headerHeight = (MediaQuery.sizeOf(context).height * 0.48).clamp(
      240.0,
      440.0,
    );
    Future<void> act(InteractionType type) => sendInteraction(
      context,
      ref,
      card,
      type,
      afterAction: () => context.pop(),
    );

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: headerHeight,
            backgroundColor: scheme.surface,
            leading: const Padding(
              padding: EdgeInsets.all(Spacing.xs),
              child: _OnPhotoCircle(child: BackButton()),
            ),
            actions: [
              _OnPhotoCircle(
                child: SafetyShieldButton(
                  target: SafetyTarget(
                    userId: card.userId,
                    displayName: card.displayName,
                  ),
                  onHide: () => act(InteractionType.hide),
                  afterEnded: () => context.pop(),
                ),
              ),
              const SizedBox(width: Spacing.sm),
            ],
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: _PhotoPager(card: card),
            ),
          ),
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: Spacing.maxContentWidth,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.lg,
                    Spacing.lg,
                    Spacing.lg,
                    Spacing.xl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IntentionBadge(intention: card.intention),
                      const SizedBox(height: Spacing.sm),
                      Semantics(
                        header: true,
                        child: Text(
                          '${card.displayName}, ${card.age}',
                          style: theme.textTheme.headlineMedium,
                        ),
                      ),
                      if (place.isNotEmpty) ...[
                        const SizedBox(height: Spacing.xs),
                        Row(
                          children: [
                            Icon(
                              Icons.place_outlined,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                              semanticLabel: 'Area',
                            ),
                            const SizedBox(width: Spacing.xs),
                            Expanded(
                              child: Text(
                                place,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (card.bio != null && card.bio!.isNotEmpty) ...[
                        const SizedBox(height: Spacing.lg),
                        _SectionTitle(S.aboutThem),
                        const SizedBox(height: Spacing.sm),
                        Text(card.bio!, style: theme.textTheme.bodyLarge),
                      ],
                      if (card.sharedInterests.isNotEmpty) ...[
                        const SizedBox(height: Spacing.lg),
                        _SectionTitle(S.interestsInCommon),
                        const SizedBox(height: Spacing.sm),
                        Wrap(
                          spacing: Spacing.sm,
                          runSpacing: Spacing.sm,
                          children: [
                            for (final interest in card.sharedInterests)
                              BhetTag(label: interest.name, highlighted: true),
                          ],
                        ),
                      ],
                      if (card.whyShown.isNotEmpty) ...[
                        const SizedBox(height: Spacing.lg),
                        WhyShownBox(text: card.whyShown),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _DetailActions(
        name: card.displayName,
        onPass: busy ? null : () => act(InteractionType.pass),
        onHide: busy ? null : () => act(InteractionType.hide),
        onLike: busy ? null : () => act(InteractionType.like),
        busy: busy,
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// A white circle behind a header button, so it shows on any photo.
class _OnPhotoCircle extends StatelessWidget {
  const _OnPhotoCircle({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest.withValues(alpha: 0.92),
        shape: BoxShape.circle,
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: scheme.onSurface),
        child: child,
      ),
    );
  }
}

/// The photos, one page each, with dots showing which one is on screen.
class _PhotoPager extends StatefulWidget {
  const _PhotoPager({required this.card});

  final DiscoveryCard card;

  @override
  State<_PhotoPager> createState() => _PhotoPagerState();
}

class _PhotoPagerState extends State<_PhotoPager> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final scheme = Theme.of(context).colorScheme;
    final heroTag = HeroTags.discoverPhoto(card.userId);
    if (card.photos.isEmpty) {
      return PhotoHero(
        tag: heroTag,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [scheme.primaryContainer, scheme.secondaryContainer],
            ),
          ),
          child: Center(child: UserAvatar(name: card.displayName, radius: 56)),
        ),
      );
    }
    final count = card.photos.length;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView(
          onPageChanged: (page) => setState(() => _page = page),
          children: [
            for (final (index, photo) in card.photos.indexed)
              // The first photo is the one on the card; it flies in.
              PhotoHero(
                tag: index == 0 ? heroTag : null,
                child: NetworkPhoto(
                  url: photo.url,
                  semanticLabel: S.photoOf(index + 1, count, card.displayName),
                ),
              ),
          ],
        ),
        if (count > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: Spacing.md,
            child: ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < count; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _page ? 20 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _page
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.55),
                        borderRadius: Radii.pillAll,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Pass and Hide as round buttons, Like as the wide pink button.
class _DetailActions extends StatelessWidget {
  const _DetailActions({
    required this.name,
    required this.onPass,
    required this.onHide,
    required this.onLike,
    required this.busy,
  });

  final String name;
  final VoidCallback? onPass;
  final VoidCallback? onHide;
  final VoidCallback? onLike;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.md,
            Spacing.sm + 4,
            Spacing.md,
            Spacing.sm + 4,
          ),
          child: Row(
            children: [
              RoundActionButton(
                icon: Icons.close_rounded,
                tooltip: S.pass,
                semanticLabel: S.passLabel(name),
                onPressed: onPass,
                size: 52,
              ),
              const SizedBox(width: Spacing.sm),
              RoundActionButton(
                icon: Icons.visibility_off_outlined,
                tooltip: S.hide,
                semanticLabel: S.hideLabel(name),
                onPressed: onHide,
                size: 52,
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Semantics(
                  label: S.likeLabel(name),
                  button: true,
                  enabled: onLike != null,
                  excludeSemantics: true,
                  child: BhetButton.primary(
                    label: S.like,
                    icon: Icons.favorite_rounded,
                    onPressed: onLike,
                    isLoading: busy,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
