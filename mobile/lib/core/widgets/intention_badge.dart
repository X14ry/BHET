import 'package:flutter/material.dart';

import '../models/intention.dart';
import '../theme/colors.dart';
import '../theme/spacing.dart';

/// "Friends" / "Dating" badge: text + icon + colour, so it reads without colour.
class IntentionBadge extends StatelessWidget {
  const IntentionBadge({super.key, required this.intention});

  final Intention intention;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (icon, color) = switch (intention) {
      Intention.friends => (
        Icons.diversity_3,
        dark ? AppColors.friendsDark : AppColors.friends,
      ),
      Intention.dating => (
        Icons.favorite,
        dark ? AppColors.datingDark : AppColors.dating,
      ),
    };
    return Semantics(
      label: 'Looking for ${intention.label.toLowerCase()}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm + 2,
          vertical: Spacing.xs,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: Spacing.xs),
            // Shrinks (with an ellipsis) instead of overflowing a narrow row.
            Flexible(
              child: Text(
                intention.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: color, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
