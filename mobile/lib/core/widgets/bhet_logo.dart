import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// The BHET mark: two interlocking rings, one for each intention (teal for
/// Friends, pink for Dating). Same drawing as the launcher icon
/// (tool/generate_icons.dart). Decorative: the app name is always shown
/// next to it, so screen readers skip it.
class BhetLogo extends StatelessWidget {
  const BhetLogo({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: _RingsPainter()),
    );
  }
}

class _RingsPainter extends CustomPainter {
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
    final friends = ring(AppColors.logoFriends);
    final dating = ring(AppColors.logoDating);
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
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
