import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// The BHET mark: two interlocking rings, one for each intention (teal for
/// Friends, pink for Dating). The app icon and launch screen draw the same
/// rings in white on pink (tool/generate_icons.dart). Decorative: the app name is always shown
/// next to it, so screen readers skip it.
///
/// [color] draws a one-colour mark (white on the pink splash): the right
/// ring is slightly transparent so the interlock still reads.
class BhetLogo extends StatelessWidget {
  const BhetLogo({super.key, this.size = 96, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _RingsPainter(color),
      ),
    );
  }
}

/// The white mark above the word "BHET", for the pink splash and welcome
/// screens. Screen readers hear "BHET".
class BhetWordmark extends StatelessWidget {
  const BhetWordmark({super.key, this.size = 120});

  /// Width of the mark; the word scales with it.
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'BHET',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BhetLogo(size: size, color: Colors.white),
          SizedBox(height: size * 0.08),
          Text(
            'BHET',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.3,
              fontWeight: FontWeight.w800,
              letterSpacing: size * 0.06,
            ),
          ),
        ],
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.color);

  final Color? color;

  // Geometry in a 54 x 36 box (the icon's 108-unit grid, cropped to the
  // rings), scaled to fit the canvas.
  static const _width = 54.0;
  static const _height = 36.0;
  static const _radius = 15.0;
  static const _stroke = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _width;
    canvas
      ..save()
      ..translate(0, (size.height - _height * scale) / 2)
      ..scale(scale);
    const left = Offset(18, 18);
    const right = Offset(36, 18);
    Paint ring(Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..color = color
      ..isAntiAlias = true;
    final friends = ring(color ?? AppColors.logoFriends);
    final dating = ring(color?.withValues(alpha: 0.75) ?? AppColors.logoDating);
    canvas
      ..drawCircle(left, _radius, friends)
      ..drawCircle(right, _radius, dating)
      // Interlock: the left ring passes over the right one at the top.
      ..save()
      ..clipRect(const Rect.fromLTWH(0, 0, _width, _height / 2))
      ..drawCircle(left, _radius, friends)
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_RingsPainter oldDelegate) => oldDelegate.color != color;
}
