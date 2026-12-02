import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/widgets/bhet_segmented.dart';
import '../../../../core/widgets/profile_card.dart';
import '../../../../core/widgets/photo_hero.dart';
import '../../../preferences/data/models/preferences.dart';
import '../../../preferences/providers/preferences_providers.dart';
import '../../../safety/data/models/safety_models.dart';
import '../../../safety/presentation/widgets/safety_sheet.dart';
import '../../data/models/discovery_models.dart';
import '../../providers/discovery_providers.dart';

/// One discovery card (Figma "Discover"): the design's [ProfileCard] with
/// the safety shield on the photo. [onHide] is the shield menu's "Hide".
class DiscoveryCardView extends StatelessWidget {
  const DiscoveryCardView({
    super.key,
    required this.card,
    this.onOpen,
    this.onHide,
  });

  final DiscoveryCard card;

  /// Opens the full profile.
  final VoidCallback? onOpen;
  final Future<void> Function()? onHide;

  @override
  Widget build(BuildContext context) {
    return ProfileCard(
      name: card.displayName,
      age: card.age,
      intention: card.intention,
      photoUrl: card.photos.isEmpty ? null : card.photos.first.url,
      area: card.areaLabel,
      distanceLabel: card.distanceBand,
      sharedInterests: [for (final i in card.sharedInterests) i.name],
      reason: card.whyShown.isEmpty ? null : card.whyShown,
      onTap: onOpen,
      heroTag: HeroTags.discoverPhoto(card.userId),
      trailing: SafetyShieldButton(
        onImage: true,
        target: SafetyTarget(
          userId: card.userId,
          displayName: card.displayName,
        ),
        onHide: onHide,
      ),
    );
  }
}

/// The round buttons under the card: Pass (grey cross), Hide (small, eye
/// with a slash) and Like (large, pink heart). Each has its own shape and
/// icon, a tooltip and a spoken label naming the person ("Like Maya").
/// Null callbacks disable the buttons (while an answer is pending).
class DiscoverActionBar extends StatelessWidget {
  const DiscoverActionBar({
    super.key,
    required this.name,
    required this.onPass,
    required this.onHide,
    required this.onLike,
  });

  final String name;
  final VoidCallback? onPass;
  final VoidCallback? onHide;
  final VoidCallback? onLike;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        RoundActionButton(
          icon: Icons.close_rounded,
          tooltip: S.pass,
          semanticLabel: S.passLabel(name),
          onPressed: onPass,
        ),
        const SizedBox(width: Spacing.lg),
        RoundActionButton(
          icon: Icons.visibility_off_outlined,
          tooltip: S.hide,
          semanticLabel: S.hideLabel(name),
          onPressed: onHide,
          size: 48,
        ),
        const SizedBox(width: Spacing.lg),
        RoundActionButton(
          icon: Icons.favorite_rounded,
          tooltip: S.like,
          semanticLabel: S.likeLabel(name),
          onPressed: onLike,
          size: 64,
          filled: true,
        ),
      ],
    );
  }
}

/// A circular icon button from the design: white with a soft shadow, or
/// pink-filled ([filled]) for the main action. At least 48 dp.
class RoundActionButton extends StatelessWidget {
  const RoundActionButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.semanticLabel,
    required this.onPressed,
    this.size = 56,
    this.filled = false,
  });

  final IconData icon;
  final String tooltip;

  /// Exactly what screen readers hear (the tooltip is not read as well).
  final String semanticLabel;
  final VoidCallback? onPressed;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final background = filled
        ? (enabled ? scheme.primary : scheme.surfaceContainerHighest)
        : scheme.surfaceContainerLowest;
    final foreground = filled
        ? (enabled ? scheme.onPrimary : scheme.onSurfaceVariant)
        : (enabled ? scheme.onSurfaceVariant : scheme.outlineVariant);
    return Semantics(
      label: semanticLabel,
      button: true,
      enabled: enabled,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: Shadows.card,
            border: filled ? null : Border.all(color: scheme.outlineVariant),
          ),
          child: Material(
            color: background,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: Icon(icon, color: foreground, size: size * 0.45),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Why you're seeing this" (Figma profile detail): a soft pink box built
/// by the server from real shared facts. Read as one sentence.
class WhyShownBox extends StatelessWidget {
  const WhyShownBox({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      container: true,
      label: '${S.whyShown}: $text',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Spacing.md),
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: 0.55),
          borderRadius: Radii.cardAll,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.auto_awesome_outlined, color: scheme.primary, size: 20),
            const SizedBox(width: Spacing.sm + 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    S.whyShown,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    text,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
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

/// "Friends · Dating · Both" at the top of Discover: a shortcut for the
/// "Looking for" match filter. Saving it reloads the cards. Hidden when
/// the filters cannot be loaded (the filters screen shows the error).
class IntentionFilterToggle extends ConsumerWidget {
  const IntentionFilterToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final saving = ref.watch(preferencesSaverProvider).isLoading;
    if (prefs.hasError && !prefs.hasValue) return const SizedBox.shrink();
    final current = prefs.value;

    Future<void> change(IntentionFilter filter) async {
      final messenger = ScaffoldMessenger.of(context);
      final saved = await ref
          .read(preferencesSaverProvider.notifier)
          .save(current!.copyWith(intentionFilter: filter));
      if (saved == null) {
        final error = ref.read(preferencesSaverProvider.notifier).error;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text(error?.message ?? S.intentionSaveFailed)),
          );
      }
    }

    return Semantics(
      container: true,
      label: S.showingFor,
      child: BhetSegmentedControl<IntentionFilter>(
        segments: [
          for (final f in IntentionFilter.values)
            BhetSegment(value: f, label: f.label),
        ],
        selected: current?.intentionFilter,
        onChanged: current == null || saving ? null : change,
      ),
    );
  }
}

/// Like / pass / hide one card, from the buttons, a swipe or the shield
/// menu. A mutual like opens the "It's mutual" screen.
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

  // Felt as the card leaves (a swipe or a button): a like is firmer than a
  // pass or hide, and a match firmer still.
  switch (type) {
    case InteractionType.like:
      Haptics.like();
    case InteractionType.pass || InteractionType.hide:
      Haptics.pass();
  }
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
    Haptics.match();
    router.push(AppRoutes.mutual(connection.id), extra: connection);
  }
}
