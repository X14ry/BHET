import 'package:flutter/material.dart';

import '../theme/spacing.dart';
import '../utils/money.dart';

/// The price of an activity: "Free" in a teal pill, or "Rs 1,200" in a
/// pink pill. [large] is for detail and payment summaries.
class PriceTag extends StatelessWidget {
  const PriceTag({super.key, required this.amount, this.large = false});

  /// Rupees; null or 0 means free.
  final num? amount;
  final bool large;

  bool get isFree => amount == null || amount == 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = isFree ? 'Free' : formatNpr(amount!);
    final (background, foreground) = isFree
        ? (scheme.secondaryContainer, scheme.onSecondaryContainer)
        : (scheme.primaryContainer, scheme.onPrimaryContainer);
    final style = large
        ? theme.textTheme.titleMedium
        : theme.textTheme.labelMedium;
    return Semantics(
      container: true,
      label: isFree ? 'Free' : 'Price $text',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: large ? Spacing.md : Spacing.sm + 2,
          vertical: large ? Spacing.sm : Spacing.xs,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: Radii.pillAll,
        ),
        child: Text(
          text,
          maxLines: 1,
          style: style?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
