import 'package:flutter/material.dart';

import '../theme/spacing.dart';

/// One choice in a [BhetSegmentedControl].
class BhetSegment<T> {
  const BhetSegment({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// The pill toggle at the top of Discover ("Friends · Dating · Both"): a
/// light grey track with the chosen segment raised as a white pill with
/// bold pink text.
///
/// The chosen segment differs by shape (raised pill), weight (bold) and
/// colour, and screen readers hear each segment as a selected / not
/// selected button in one group. 48 dp tall; labels shorten with an
/// ellipsis instead of overflowing at 200% text size.
class BhetSegmentedControl<T> extends StatelessWidget {
  const BhetSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<BhetSegment<T>> segments;

  /// Null when nothing is chosen yet (for example while loading).
  final T? selected;

  /// Null disables the control.
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: Spacing.minTouchTarget),
      padding: const EdgeInsets.all(Spacing.xs),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: Radii.pillAll,
      ),
      child: Row(
        children: [
          for (final segment in segments)
            Expanded(
              child: _Segment<T>(
                segment: segment,
                selected: segment.value == selected,
                onTap: onChanged == null
                    ? null
                    : () {
                        if (segment.value != selected) {
                          onChanged!(segment.value);
                        }
                      },
              ),
            ),
        ],
      ),
    );
  }
}

class _Segment<T> extends StatelessWidget {
  const _Segment({required this.segment, required this.selected, this.onTap});

  final BhetSegment<T> segment;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = onTap != null;
    final foreground = !enabled
        ? scheme.onSurfaceVariant.withValues(alpha: 0.7)
        : selected
        ? scheme.primary
        : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      inMutuallyExclusiveGroup: true,
      label: segment.label,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected ? scheme.surfaceContainerLowest : Colors.transparent,
          borderRadius: Radii.pillAll,
          boxShadow: selected ? Shadows.card : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.sm,
                  vertical: Spacing.xs + 2,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (segment.icon != null) ...[
                      Icon(segment.icon, size: 16, color: foreground),
                      const SizedBox(width: Spacing.xs),
                    ],
                    Flexible(
                      child: Text(
                        segment.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: foreground,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
