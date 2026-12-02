import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// Artwork for an activity without a photo: a brand gradient per kind of
/// activity with a large white icon. Decorative: the title says what it is.
class ActivityArt extends StatelessWidget {
  const ActivityArt({super.key, required this.kind, this.iconSize = 40});

  /// OUTDOORS, FOOD, GAMES, CULTURE or SPORTS (anything else looks like OUTDOORS).
  final String kind;
  final double iconSize;

  static (List<Color>, IconData) styleFor(String kind) => switch (kind) {
    'FOOD' => (
      const [Color(0xFFF59E0B), BhetColors.pink],
      Icons.restaurant_rounded,
    ),
    'GAMES' => (
      const [Color(0xFF7C3AED), BhetColors.pink],
      Icons.extension_rounded,
    ),
    'CULTURE' => (
      const [BhetColors.pink, BhetColors.pinkDeep],
      Icons.account_balance_rounded,
    ),
    'SPORTS' => (
      const [Color(0xFF2563EB), BhetColors.teal],
      Icons.sports_soccer_rounded,
    ),
    _ => (const [BhetColors.teal, Color(0xFF16A34A)], Icons.hiking_rounded),
  };

  @override
  Widget build(BuildContext context) {
    final (colors, icon) = styleFor(kind);
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Icon(icon, size: iconSize, color: Colors.white),
        ),
      ),
    );
  }
}
