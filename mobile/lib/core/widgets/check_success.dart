import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The big check in a soft circle ("You're ready", "Booking confirmed").
/// The circle grows in and the tick draws itself once (about 0.7 s); with
/// the phone's "remove animations" setting on, it appears finished.
///
/// Screen readers hear [semanticLabel] (the screen's title usually says
/// the rest).
class CheckSuccess extends StatefulWidget {
  const CheckSuccess({
    super.key,
    this.size = 120,
    this.color,
    this.semanticLabel = 'Success',
  });

  final double size;

  /// Defaults to the theme's secondary (teal), as in the design.
  final Color? color;
  final String semanticLabel;

  @override
  State<CheckSuccess> createState() => _CheckSuccessState();
}

class _CheckSuccessState extends State<CheckSuccess>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? Theme.of(context).colorScheme.secondary;
    return Semantics(
      label: widget.semanticLabel,
      image: true,
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: _CheckPainter(progress: _controller.value, color: color),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;

    // 0 – 0.5: the circles grow (with a little overshoot); 0.4 – 1: the tick.
    final grow = Curves.easeOutBack.transform((progress / 0.5).clamp(0.0, 1.0));
    final tick = Curves.easeOut.transform(
      ((progress - 0.4) / 0.6).clamp(0.0, 1.0),
    );

    canvas
      ..drawCircle(
        center,
        radius * grow,
        Paint()..color = color.withValues(alpha: 0.12),
      )
      ..drawCircle(
        center,
        radius * 0.7 * grow,
        Paint()..color = color.withValues(alpha: 0.22),
      )
      ..drawCircle(center, radius * 0.48 * grow, Paint()..color = color);

    if (tick == 0) return;
    final s = radius * 0.48;
    final path = Path()
      ..moveTo(center.dx - s * 0.45, center.dy + s * 0.02)
      ..lineTo(center.dx - s * 0.1, center.dy + s * 0.36)
      ..lineTo(center.dx + s * 0.48, center.dy - s * 0.3);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * tick),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(3, s * 0.16)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.color != color;
}
