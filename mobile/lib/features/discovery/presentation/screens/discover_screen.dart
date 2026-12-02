import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_logo.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/loading_skeleton.dart';
import '../../../notifications/presentation/widgets/notification_bell.dart';
import '../../data/models/discovery_models.dart';
import '../../providers/discovery_providers.dart';
import '../widgets/discovery_card_view.dart';

/// Discover (Figma "Discover"): the logo and title, the Friends / Dating /
/// Both toggle, a stack of swipeable profile cards and round Pass / Hide /
/// Like buttons. Swipe right to like, left to pass; the buttons do the same
/// with the same animation (none when the phone asks for less motion).
///
/// Loading shows a skeleton card, an empty feed "No one new nearby" with
/// "Expand filters", and errors a retry.
class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(discoveryFeedProvider);
    final sending = ref.watch(interactionSenderProvider).isLoading;
    Future<void> refresh() =>
        ref.read(discoveryFeedProvider.notifier).refresh();
    void openFilters() => context.push(AppRoutes.editPreferences);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: Spacing.md,
        title: Row(
          children: [
            const BhetLogo(size: 30),
            const SizedBox(width: Spacing.sm + 2),
            Flexible(
              child: Semantics(
                header: true,
                child: const Text(
                  S.discoverTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
        actions: [
          const NotificationBell(),
          IconButton(
            tooltip: S.preferencesTitle,
            icon: const Icon(Icons.tune_rounded),
            onPressed: openFilters,
          ),
          const SizedBox(width: Spacing.xs),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                Spacing.md,
                Spacing.xs,
                Spacing.md,
                Spacing.xs,
              ),
              child: IntentionFilterToggle(),
            ),
            Expanded(
              child: feed.when(
                skipLoadingOnRefresh: false,
                loading: () => const _CardLoading(),
                error: (error, _) => ErrorState.from(error, onRetry: refresh),
                data: (data) {
                  if (data.cards.isNotEmpty) {
                    return _CardStack(cards: data.cards);
                  }
                  // Still waiting for the answer on the last card (a refusal
                  // puts it back), or for the next page.
                  if (data.loadingMore || sending) return const _CardLoading();
                  return _Refreshable(
                    onRefresh: refresh,
                    child: EmptyState(
                      icon: Icons.travel_explore_rounded,
                      title: S.noOneNew,
                      message: S.noOneNewBody,
                      primaryLabel: S.adjustPreferences,
                      onPrimary: openFilters,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Discovery loading": a shimmering placeholder card.
class _CardLoading extends StatelessWidget {
  const _CardLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(Spacing.md, Spacing.sm, Spacing.md, 0),
      child: LoadingSkeleton.card(label: S.findingPeople),
    );
  }
}

/// Pull down to reload, even when [child] is shorter than the screen.
class _Refreshable extends StatelessWidget {
  const _Refreshable({required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// The swipeable cards and the buttons under them.
///
/// The feed removes a card as soon as it is acted on (and puts it back if
/// the server refuses), so the swiper is rebuilt for each new top card and
/// never advances by itself: a finished swipe only sends the interaction.
/// Until the answer arrives the card stays hidden here, so it does not
/// flash back into place for a frame.
class _CardStack extends ConsumerStatefulWidget {
  const _CardStack({required this.cards});

  final List<DiscoveryCard> cards;

  @override
  ConsumerState<_CardStack> createState() => _CardStackState();
}

class _CardStackState extends ConsumerState<_CardStack> {
  final _controller = CardSwiperController();
  final _leaving = <int>{};

  /// A button started a swipe animation that has not finished yet.
  bool _swiping = false;

  @override
  void didUpdateWidget(_CardStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new top card (e.g. after a refresh) means no swipe is in flight.
    if (oldWidget.cards.firstOrNull?.userId !=
        widget.cards.firstOrNull?.userId) {
      _swiping = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _act(DiscoveryCard card, InteractionType type) async {
    setState(() {
      _swiping = false;
      _leaving.add(card.userId);
    });
    try {
      await sendInteraction(context, ref, card, type);
    } finally {
      if (mounted) setState(() => _leaving.remove(card.userId));
    }
  }

  /// From a button: animate the card off the screen, then act (straight
  /// away when animations are turned off).
  void _animateThenAct(DiscoveryCard card, InteractionType type) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _act(card, type);
      return;
    }
    setState(() => _swiping = true);
    _controller.swipe(switch (type) {
      InteractionType.like => CardSwiperDirection.right,
      InteractionType.pass => CardSwiperDirection.left,
      InteractionType.hide => CardSwiperDirection.top,
    });
  }

  bool _onSwipe(DiscoveryCard card, CardSwiperDirection direction) {
    final type = switch (direction) {
      CardSwiperDirection.right => InteractionType.like,
      CardSwiperDirection.left => InteractionType.pass,
      CardSwiperDirection.top => InteractionType.hide,
      _ => null,
    };
    if (type != null) _act(card, type);
    // The feed drops the card itself; the swiper must not move on as well.
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(interactionSenderProvider).isLoading;
    final cards = [
      for (final card in widget.cards)
        if (!_leaving.contains(card.userId)) card,
    ];
    if (cards.isEmpty) return const _CardLoading();
    final top = cards.first;
    final locked = busy || _swiping;

    void openProfile(DiscoveryCard card) =>
        context.push(AppRoutes.discoverProfile, extra: card);

    return Column(
      children: [
        Expanded(
          // The swiper's drag area is announced with how to use it; the
          // buttons below do the same for screen-reader users.
          child: Semantics(
            container: true,
            label: S.swipeHint,
            child: CardSwiper(
              // A fresh swiper for every top card (see the class comment).
              key: ValueKey('swiper:${top.userId}'),
              controller: _controller,
              cardsCount: cards.length,
              numberOfCardsDisplayed: math.min(2, cards.length),
              isLoop: false,
              isDisabled: locked,
              allowedSwipeDirection: const AllowedSwipeDirection.symmetric(
                horizontal: true,
              ),
              padding: const EdgeInsets.fromLTRB(
                Spacing.md,
                Spacing.sm,
                Spacing.md,
                Spacing.lg,
              ),
              backCardOffset: const Offset(0, 18),
              scale: 0.95,
              maxAngle: 18,
              threshold: 40,
              duration: const Duration(milliseconds: 220),
              onSwipe: (index, _, direction) =>
                  _onSwipe(cards[index], direction),
              cardBuilder: (context, index, _, _) {
                final card = cards[index];
                final view = DiscoveryCardView(
                  key: ValueKey('card:${card.userId}'),
                  card: card,
                  onOpen: () => openProfile(card),
                  onHide: () => _act(card, InteractionType.hide),
                );
                // Only the top card is read out and tappable.
                return index == 0
                    ? view
                    : IgnorePointer(child: ExcludeSemantics(child: view));
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: Spacing.md),
          child: DiscoverActionBar(
            name: top.displayName,
            onPass: locked
                ? null
                : () => _animateThenAct(top, InteractionType.pass),
            onHide: locked
                ? null
                : () => _animateThenAct(top, InteractionType.hide),
            onLike: locked
                ? null
                : () => _animateThenAct(top, InteractionType.like),
          ),
        ),
      ],
    );
  }
}
