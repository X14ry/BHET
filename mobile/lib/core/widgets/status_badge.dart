import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../theme/spacing.dart';

/// The colour family of a [StatusBadge].
enum BadgeTone { neutral, brand, success, warning, danger, info }

/// A small pill with an icon and text ("Verified", "Pending", "Paid").
/// Always icon + text + colour, so the status reads without colour.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.icon,
    this.tone = BadgeTone.neutral,
  });

  /// Identity verification states (screen 23).
  const StatusBadge.verified({super.key})
    : label = 'Verified',
      icon = Icons.verified_rounded,
      tone = BadgeTone.success;

  const StatusBadge.pending({super.key})
    : label = 'Pending',
      icon = Icons.schedule_rounded,
      tone = BadgeTone.warning;

  const StatusBadge.notVerified({super.key})
    : label = 'Not verified',
      icon = Icons.gpp_maybe_outlined,
      tone = BadgeTone.neutral;

  final String label;
  final IconData icon;
  final BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = theme.extension<StatusColors>() ?? StatusColors.light;
    final (background, foreground) = switch (tone) {
      BadgeTone.neutral => (
        scheme.surfaceContainerHigh,
        scheme.onSurfaceVariant,
      ),
      BadgeTone.brand => (scheme.primaryContainer, scheme.onPrimaryContainer),
      BadgeTone.success => (status.success, status.onSuccess),
      BadgeTone.warning => (status.warning, status.onWarning),
      BadgeTone.danger => (scheme.errorContainer, scheme.onErrorContainer),
      BadgeTone.info => (status.info, status.onInfo),
    };
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm + 2,
          vertical: Spacing.xs,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: Radii.pillAll,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: foreground),
            const SizedBox(width: Spacing.xs),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
