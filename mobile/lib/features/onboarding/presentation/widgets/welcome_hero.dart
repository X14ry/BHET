import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/colors.dart';

/// The welcome photo. Drop the Figma photo (friends outdoors) at
/// `assets/images/welcome.jpg` and it is used; until then a brand
/// illustration (pink to teal with soft circles) fills the space, so the
/// screen never shows a broken image.
class WelcomeHero extends StatelessWidget {
  const WelcomeHero({super.key});

  static const asset = 'assets/images/welcome.jpg';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: S.welcomeHero,
      child: ExcludeSemantics(
        child: Image.asset(
          asset,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) =>
              const _HeroIllustration(),
        ),
      ),
    );
  }
}

class _HeroIllustration extends StatelessWidget {
  const _HeroIllustration();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [BhetColors.pink, BhetColors.pinkDeep, BhetColors.teal],
          stops: [0, 0.5, 1],
        ),
      ),
      child: CustomPaint(painter: _CirclesPainter()),
    );
  }
}

/// Overlapping translucent circles: two people meeting, in the spirit of
/// the logo's interlocking rings.
class _CirclesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    void circle(double x, double y, double r, double alpha) =>
        canvas.drawCircle(
          Offset(w * x, h * y),
          w * r,
          Paint()..color = Colors.white.withValues(alpha: alpha),
        );
    circle(0.15, 0.12, 0.35, 0.10);
    circle(0.85, 0.22, 0.45, 0.08);
    circle(0.38, 0.30, 0.22, 0.14);
    circle(0.62, 0.30, 0.22, 0.14);
    circle(0.50, 0.55, 0.60, 0.05);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
