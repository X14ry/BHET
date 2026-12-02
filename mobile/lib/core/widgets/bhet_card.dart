import 'package:flutter/material.dart';

import '../theme/spacing.dart';

/// White rounded surface (16 dp corners, soft shadow) that groups content.
/// With [onTap] the whole card is one button with a ripple clipped to the
/// corners; give it a [semanticLabel] when its content alone isn't clear.
class BhetCard extends StatelessWidget {
  const BhetCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Spacing.md),
    this.onTap,
    this.color,
    this.semanticLabel,
    this.borderRadius = Radii.cardAll,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// Defaults to the theme's card surface (white in light mode).
  final Color? color;
  final String? semanticLabel;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final content = Padding(padding: padding, child: child);
    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          // Shadows barely show on dark surfaces, so dark mode uses a border.
          boxShadow: dark ? null : Shadows.card,
          border: dark ? Border.all(color: scheme.outlineVariant) : null,
        ),
        child: Material(
          color: color ?? scheme.surfaceContainerLowest,
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: onTap == null
              ? content
              : InkWell(onTap: onTap, child: content),
        ),
      ),
    );
  }
}
