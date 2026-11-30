import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/utils/submit_notifier.dart';
import '../../auth/providers/auth_controller.dart';
import '../../connections/providers/connections_providers.dart';
import '../data/models/discovery_models.dart';
import '../data/repository/discovery_repository.dart';

@immutable
class DiscoveryFeed {
  const DiscoveryFeed({
    required this.cards,
    required this.nextCursor,
    this.loadingMore = false,
  });

  final List<DiscoveryCard> cards;
  final String? nextCursor;
  final bool loadingMore;

  DiscoveryCard? get current => cards.isEmpty ? null : cards.first;
  bool get hasMore => nextCursor != null;

  DiscoveryFeed copyWith({
    List<DiscoveryCard>? cards,
    String? Function()? nextCursor,
    bool? loadingMore,
  }) => DiscoveryFeed(
    cards: cards ?? this.cards,
    nextCursor: nextCursor != null ? nextCursor() : this.nextCursor,
    loadingMore: loadingMore ?? this.loadingMore,
  );
}

/// The card stack. Acting on a card removes it at once (and puts it back if
/// the server refuses); the next page loads before the stack runs out.
class DiscoveryFeedController extends AsyncNotifier<DiscoveryFeed> {
  static const _prefetchBelow = 3;

  DiscoveryRepository get _repo => ref.read(discoveryRepositoryProvider);

  @override
  Future<DiscoveryFeed> build() async {
    ref.watch(sessionUserIdProvider); // new cards for a different account
    final page = await _repo.fetch();
    return DiscoveryFeed(cards: page.cards, nextCursor: page.nextCursor);
  }

  /// Riverpod keeps the current cards in the loading state while this runs.
  Future<void> refresh() async {
    state = const AsyncLoading<DiscoveryFeed>();
    state = await AsyncValue.guard(build);
  }

  Future<void> _loadMoreIfLow() async {
    final feed = state.value;
    if (feed == null ||
        feed.loadingMore ||
        !feed.hasMore ||
        feed.cards.length >= _prefetchBelow) {
      return;
    }
    state = AsyncData(feed.copyWith(loadingMore: true));
    try {
      final page = await _repo.fetch(cursor: feed.nextCursor);
      final latest = state.value ?? feed;
      final seen = {for (final card in latest.cards) card.userId};
      state = AsyncData(
        latest.copyWith(
          cards: [
            ...latest.cards,
            ...page.cards.where((card) => !seen.contains(card.userId)),
          ],
          nextCursor: () => page.nextCursor,
          loadingMore: false,
        ),
      );
    } on Object {
      // Not fatal: the current cards stay; the next action or a refresh tries again.
      final latest = state.value;
      if (latest != null) {
        state = AsyncData(latest.copyWith(loadingMore: false));
      }
    }
  }

  /// Removes someone's card (they were blocked or reported elsewhere).
  void drop(int userId) {
    final feed = state.value;
    if (feed == null || !feed.cards.any((c) => c.userId == userId)) return;
    state = AsyncData(
      feed.copyWith(
        cards: [
          for (final c in feed.cards)
            if (c.userId != userId) c,
        ],
      ),
    );
    unawaited(_loadMoreIfLow());
  }

  /// Like / pass / hide. Throws ApiException (the card is restored first).
  Future<InteractionResult> act(
    DiscoveryCard card,
    InteractionType type,
  ) async {
    final before = state.value;
    if (before != null) {
      state = AsyncData(
        before.copyWith(
          cards: [
            for (final c in before.cards)
              if (c.userId != card.userId) c,
          ],
        ),
      );
    }
    try {
      final result = await _repo.interact(card.userId, type);
      if (result.matched) ref.invalidate(connectionsProvider);
      await _loadMoreIfLow();
      return result;
    } on Object {
      final now = state.value;
      if (now != null && !now.cards.any((c) => c.userId == card.userId)) {
        state = AsyncData(now.copyWith(cards: [card, ...now.cards]));
      }
      rethrow;
    }
  }
}

final discoveryFeedProvider =
    AsyncNotifierProvider<DiscoveryFeedController, DiscoveryFeed>(
      DiscoveryFeedController.new,
    );

/// One like/pass/hide from the card or the profile screen (button state + errors).
class InteractionSender extends SubmitNotifier<InteractionResult> {
  /// The result, or the error to show. Stays alive until the server answers:
  /// acting on the last card removes the buttons that watch this provider,
  /// and a match must still open the "It's mutual" screen.
  Future<(InteractionResult?, ApiException?)> send(
    DiscoveryCard card,
    InteractionType type,
  ) async {
    final link = ref.keepAlive();
    try {
      final result = await run(
        () => ref.read(discoveryFeedProvider.notifier).act(card, type),
      );
      return (result, result == null ? error : null);
    } finally {
      link.close();
    }
  }
}

final interactionSenderProvider =
    NotifierProvider.autoDispose<
      InteractionSender,
      AsyncValue<InteractionResult?>
    >(InteractionSender.new);
