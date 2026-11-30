import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/intention_badge.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../safety/data/models/safety_models.dart';
import '../../../safety/presentation/widgets/safety_sheet.dart';
import '../../data/models/discovery_models.dart';
import '../../providers/discovery_providers.dart';

/// The profile card: photo, name, age, intention badge, area + distance band,
/// "why you're seeing this", shared interests and bio, and the shield menu.
class DiscoveryCardView extends ConsumerWidget {
  const DiscoveryCardView({super.key, required this.card, this.onOpen});

  final DiscoveryCard card;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          InkWell(
            onTap: onOpen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: 4 / 3,
                  child: card.photos.isEmpty
                      ? ColoredBox(
                          color: theme.colorScheme.primaryContainer,
                          child: Center(
                            child: UserAvatar(
                              name: card.displayName,
                              radius: 48,
                            ),
                          ),
                        )
                      : NetworkPhoto(
                          url: card.photos.first.url,
                          semanticLabel: 'Photo of ${card.displayName}',
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(Spacing.md),
                  child: CardDetails(card: card, compact: true),
                ),
              ],
            ),
          ),
          // Outside the card's tap area, so it is its own button.
          Positioned(
            top: Spacing.sm,
            right: Spacing.sm,
            child: SafetyShieldButton(
              onImage: true,
              target: SafetyTarget(
                userId: card.userId,
                displayName: card.displayName,
              ),
              onHide: () =>
                  sendInteraction(context, ref, card, InteractionType.hide),
            ),
          ),
        ],
      ),
    );
  }
}

/// Text part of a card; also used on the full profile screen.
class CardDetails extends StatelessWidget {
  const CardDetails({super.key, required this.card, this.compact = false});

  final DiscoveryCard card;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final location = [
      card.areaLabel,
      card.distanceBand,
    ].whereType<String>().join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text(
                '${card.displayName}, ${card.age}',
                style: theme.textTheme.headlineSmall,
              ),
            ),
            IntentionBadge(intention: card.intention),
          ],
        ),
        if (location.isNotEmpty) ...[
          const SizedBox(height: Spacing.xs),
          Row(
            children: [
              const Icon(Icons.place_outlined, size: 18, semanticLabel: 'Area'),
              const SizedBox(width: Spacing.xs),
              Expanded(child: Text(location)),
            ],
          ),
        ],
        const SizedBox(height: Spacing.md),
        WhyShownBox(text: card.whyShown),
        if (card.sharedInterests.isNotEmpty) ...[
          const SizedBox(height: Spacing.md),
          Text(S.sharedInterests, style: theme.textTheme.titleSmall),
          const SizedBox(height: Spacing.xs),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              for (final interest in card.sharedInterests)
                Chip(label: Text(interest.name)),
            ],
          ),
        ],
        if (card.bio != null && card.bio!.isNotEmpty) ...[
          const SizedBox(height: Spacing.md),
          Text(S.aboutThem, style: theme.textTheme.titleSmall),
          const SizedBox(height: Spacing.xs),
          Text(
            card.bio!,
            maxLines: compact ? 3 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
          ),
        ],
      ],
    );
  }
}

/// "Why you're seeing this": built by the server from real shared facts.
class WhyShownBox extends StatelessWidget {
  const WhyShownBox({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '${S.whyShown}: $text',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Spacing.md),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lightbulb_outline, color: scheme.onSecondaryContainer),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    S.whyShown,
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: scheme.onSecondaryContainer),
                  ),
                  Text(
                    text,
                    style: TextStyle(color: scheme.onSecondaryContainer),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pass / Hide / Like with clear labels (also for screen readers). A mutual
/// like opens the "It's mutual" screen.
class CardActions extends ConsumerWidget {
  const CardActions({super.key, required this.card, this.afterAction});

  final DiscoveryCard card;

  /// e.g. close the full profile screen after acting.
  final VoidCallback? afterAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(interactionSenderProvider).isLoading;
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            label: S.hideLabel(card.displayName),
            button: true,
            excludeSemantics: true,
            child: OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () => sendInteraction(
                      context,
                      ref,
                      card,
                      InteractionType.hide,
                      afterAction: afterAction,
                    ),
              icon: const Icon(Icons.visibility_off_outlined),
              label: const Text(S.hide),
            ),
          ),
        ),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: Semantics(
            label: S.passLabel(card.displayName),
            button: true,
            excludeSemantics: true,
            child: OutlinedButton.icon(
              onPressed: busy
                  ? null
                  : () => sendInteraction(
                      context,
                      ref,
                      card,
                      InteractionType.pass,
                      afterAction: afterAction,
                    ),
              icon: const Icon(Icons.close),
              label: const Text(S.pass),
            ),
          ),
        ),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: Semantics(
            label: S.likeLabel(card.displayName),
            button: true,
            excludeSemantics: true,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: scheme.primary),
              onPressed: busy
                  ? null
                  : () => sendInteraction(
                      context,
                      ref,
                      card,
                      InteractionType.like,
                      afterAction: afterAction,
                    ),
              icon: const Icon(Icons.favorite),
              label: const Text(S.like),
            ),
          ),
        ),
      ],
    );
  }
}

/// Like / pass / hide one card, from the buttons or the shield menu. A
/// mutual like opens the "It's mutual" screen.
Future<void> sendInteraction(
  BuildContext context,
  WidgetRef ref,
  DiscoveryCard card,
  InteractionType type, {
  VoidCallback? afterAction,
}) async {
  // Captured before the request: the card (and these buttons) leave the
  // screen at once, so this context may be gone when the answer arrives.
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void notify(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  final (result, error) = await ref
      .read(interactionSenderProvider.notifier)
      .send(card, type);
  if (result == null) {
    notify(error?.message ?? S.unknownError);
    return;
  }
  if (type == InteractionType.hide) notify(S.hidden);
  if (context.mounted) afterAction?.call();
  final connection = result.connection;
  if (result.matched && connection != null) {
    router.push(AppRoutes.mutual(connection.id), extra: connection);
  }
}
