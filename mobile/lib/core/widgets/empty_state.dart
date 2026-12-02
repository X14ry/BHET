import 'package:flutter/material.dart';

import '../theme/spacing.dart';
import 'bhet_button.dart';

/// "Nothing here yet" screens ("No one nearby", "Go together"): an icon in
/// a soft pink circle, a title, a short explanation and up to two actions.
/// Scrolls, so it fits at 200% text size on small phones.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.illustration,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  /// Replaces the icon circle (for example a picture).
  final Widget? illustration;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Spacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Spacing.maxContentWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              illustration ?? IconHalo(icon: icon),
              const SizedBox(height: Spacing.lg),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (primaryLabel != null && onPrimary != null) ...[
                const SizedBox(height: Spacing.lg),
                BhetButton.primary(label: primaryLabel!, onPressed: onPrimary),
              ],
              if (secondaryLabel != null && onSecondary != null) ...[
                const SizedBox(height: Spacing.sm + 4),
                BhetButton.outline(
                  label: secondaryLabel!,
                  onPressed: onSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A large icon inside two soft concentric circles (the design's
/// illustration style for empty, error and success states). Decorative:
/// the text next to it says the same thing.
class IconHalo extends StatelessWidget {
  const IconHalo({super.key, required this.icon, this.color, this.size = 112});

  final IconData icon;

  /// Defaults to the theme's primary (pink).
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.primary;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: tint.withValues(alpha: 0.08),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Container(
          width: size * 0.68,
          height: size * 0.68,
          decoration: BoxDecoration(
            color: tint.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: size * 0.34, color: tint),
        ),
      ),
    );
  }
}
