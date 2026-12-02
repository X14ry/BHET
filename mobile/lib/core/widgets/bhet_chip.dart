import 'package:flutter/material.dart';

import '../theme/spacing.dart';

/// A selectable pill ("What are you into?", filters, time slots).
///
/// Selected: pink fill, white text and a check mark (so the state never
/// relies on colour alone). Unselected: white with a light outline.
/// Built on [FilterChip], so screen readers hear "selected" / "not selected"
/// and the tap target is at least 48 dp tall.
class BhetChip extends StatelessWidget {
  const BhetChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.icon,
    this.tooltip,
  });

  final String label;
  final bool selected;

  /// Null disables the chip.
  final ValueChanged<bool>? onSelected;
  final IconData? icon;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onSelected != null;
    final foreground = !enabled
        ? scheme.onSurfaceVariant
        : selected
        ? scheme.onPrimary
        : scheme.onSurface;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: onSelected,
      tooltip: tooltip,
      avatar: icon == null || selected
          ? null
          : Icon(icon, size: 18, color: foreground),
      labelStyle: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: foreground),
      side: BorderSide(
        color: selected && enabled ? scheme.primary : scheme.outlineVariant,
      ),
    );
  }
}

/// A read-only pill for facts, such as shared interests on a profile card.
/// Not tappable; [highlighted] tints it pink (with a heart icon) for things
/// the viewer has in common.
class BhetTag extends StatelessWidget {
  const BhetTag({
    super.key,
    required this.label,
    this.icon,
    this.highlighted = false,
    this.onImage = false,
  });

  final String label;
  final IconData? icon;
  final bool highlighted;

  /// Drawn over a photo: a translucent dark pill with white text.
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground, border) = onImage
        ? (
            Colors.black.withValues(alpha: 0.45),
            Colors.white,
            Colors.transparent,
          )
        : highlighted
        ? (
            scheme.primaryContainer,
            scheme.onPrimaryContainer,
            scheme.primaryContainer,
          )
        : (
            scheme.surfaceContainerLowest,
            scheme.onSurface,
            scheme.outlineVariant,
          );
    final shownIcon = icon ?? (highlighted ? Icons.favorite_rounded : null);
    return Semantics(
      container: true,
      label: highlighted ? '$label, in common' : label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm + 4,
          vertical: Spacing.xs + 2,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: Radii.pillAll,
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (shownIcon != null) ...[
              Icon(shownIcon, size: 14, color: foreground),
              const SizedBox(width: Spacing.xs),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
