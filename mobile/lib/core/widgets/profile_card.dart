import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/intention.dart';
import '../theme/spacing.dart';
import 'bhet_chip.dart';
import 'intention_badge.dart';
import 'network_photo.dart';
import 'photo_hero.dart';

/// The discovery card ("Maya Chen, 26"): a large rounded photo with the
/// name, age and area over a dark fade, the intention badge in the corner,
/// then interests in common and a "why you're seeing this" line.
///
/// Fills the height it is given (inside a swiper); with unbounded height
/// (in a list) the photo keeps a 4:5 ratio. [trailing] sits on the photo's
/// top-right corner, for the safety shield.
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.name,
    required this.age,
    required this.intention,
    this.photoUrl,
    this.area,
    this.distanceLabel,
    this.sharedInterests = const [],
    this.otherInterests = const [],
    this.reason,
    this.onTap,
    this.trailing,
    this.heroTag,
  });

  final String name;
  final int age;
  final Intention intention;
  final String? photoUrl;

  /// "Lalitpur" (never an exact location).
  final String? area;

  /// "Within 5 km".
  final String? distanceLabel;
  final List<String> sharedInterests;
  final List<String> otherInterests;

  /// "Why you're seeing this" text.
  final String? reason;

  /// Opens the full profile.
  final VoidCallback? onTap;
  final Widget? trailing;

  /// When set, the photo flies to the screen [onTap] opens (a [PhotoHero]
  /// with the same tag there).
  final Object? heroTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final place = [?area, ?distanceLabel].join(' · ');

    final photo = Stack(
      fit: StackFit.expand,
      children: [
        PhotoHero(
          tag: heroTag,
          child: photoUrl != null
              ? NetworkPhoto(url: photoUrl!, semanticLabel: 'Photo of $name')
              : _NoPhoto(name: name),
        ),
        // Dark fade so the white name stays readable on any photo.
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Color(0xB3000000)],
              stops: [0.5, 1],
            ),
          ),
        ),
        Positioned(
          left: Spacing.md,
          top: Spacing.md,
          right: 64,
          child: Align(
            alignment: Alignment.topLeft,
            child: Semantics(
              container: true,
              child: _OnPhoto(child: IntentionBadge(intention: intention)),
            ),
          ),
        ),
        if (trailing != null)
          Positioned(top: Spacing.sm, right: Spacing.sm, child: trailing!),
        Positioned(
          left: Spacing.md,
          right: Spacing.md,
          bottom: Spacing.md,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  '$name, $age',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
              if (place.isNotEmpty)
                Row(
                  children: [
                    const Icon(
                      Icons.place_outlined,
                      size: 16,
                      color: Colors.white,
                    ),
                    const SizedBox(width: Spacing.xs),
                    Expanded(
                      child: Text(
                        place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );

    final details = Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.sm + 4,
        Spacing.md,
        Spacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (sharedInterests.isNotEmpty || otherInterests.isNotEmpty)
            Wrap(
              spacing: Spacing.sm - 2,
              runSpacing: Spacing.sm - 2,
              children: [
                for (final interest in sharedInterests)
                  BhetTag(label: interest, highlighted: true),
                for (final interest in otherInterests) BhetTag(label: interest),
              ],
            ),
          if (reason != null) ...[
            const SizedBox(height: Spacing.sm),
            // One announcement: "Why you're seeing this: <reason>".
            Semantics(
              container: true,
              label: '${S.whyShown}: $reason',
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.auto_awesome_outlined,
                    size: 16,
                    color: scheme.secondary,
                  ),
                  const SizedBox(width: Spacing.xs + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          S.whyShown,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.secondary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          reason!,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.hasBoundedHeight;
        return Material(
          color: scheme.surfaceContainerLowest,
          borderRadius: Radii.photoAll,
          clipBehavior: Clip.antiAlias,
          elevation: 0,
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (bounded)
                  Expanded(child: photo)
                else
                  AspectRatio(aspectRatio: 4 / 5, child: photo),
                // Never taller than half the card, so the photo stays the
                // hero even at 200% text size; the rest is in the profile.
                if (bounded)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight * 0.5,
                    ),
                    child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      child: details,
                    ),
                  )
                else
                  details,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// White pill behind a badge drawn on a photo, so it stays readable.
class _OnPhoto extends StatelessWidget {
  const _OnPhoto({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        borderRadius: Radii.pillAll,
      ),
      child: child,
    );
  }
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      label: 'No photo of $name',
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.primaryContainer, scheme.secondaryContainer],
          ),
        ),
        child: Center(
          child: ExcludeSemantics(
            child: Text(
              name.isEmpty ? '?' : name.characters.first.toUpperCase(),
              style: TextStyle(
                fontSize: 96,
                fontWeight: FontWeight.w800,
                color: scheme.primary.withValues(alpha: 0.5),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
