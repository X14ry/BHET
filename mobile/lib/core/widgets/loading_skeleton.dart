import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/spacing.dart';

/// Grey placeholder shapes with a soft moving shine, shown while a screen's
/// data loads ("Discovery loading"). Screen readers hear one "Loading"
/// announcement instead of the shapes.
///
/// The shine is skipped when the phone's "remove animations" setting is on.
/// It repeats forever, so widget tests should `pump`, not `pumpAndSettle`,
/// while it is on screen.
class LoadingSkeleton extends StatelessWidget {
  const LoadingSkeleton({super.key, required this.child, this.label});

  /// A discovery card: big photo, name line, tags.
  const LoadingSkeleton.card({super.key, this.label})
    : child = const _CardSkeleton();

  /// A list of rows with an avatar or thumbnail (chats, activities).
  LoadingSkeleton.list({
    super.key,
    this.label,
    int rows = 6,
    bool square = false,
  }) : child = _ListSkeleton(rows: rows, square: square);

  /// Arrange [SkeletonBox]es in [child] to mirror the real layout.
  final Widget child;

  /// What is loading, e.g. "Loading people near you".
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label ?? S.loading,
      liveRegion: true,
      excludeSemantics: true,
      child: _Shimmer(child: child),
    );
  }
}

/// One grey placeholder block.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 14,
    this.radius = Radii.sm,
    this.circle = false,
  });

  final double? width;
  final double height;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: circle ? height : width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circle ? null : BorderRadius.circular(radius),
      ),
    );
  }
}

class _Shimmer extends StatefulWidget {
  const _Shimmer({required this.child});

  final Widget child;

  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shine = dark ? Colors.white24 : Colors.white70;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value * 3 - 1; // sweeps from -1 to 2
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(t - 1, -0.3),
            end: Alignment(t + 1, 0.3),
            colors: [Colors.transparent, shine, Colors.transparent],
            stops: const [0.35, 0.5, 0.65],
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}

class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const photo = SkeletonBox(
          width: double.infinity,
          height: double.infinity,
          radius: Radii.photo,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (constraints.hasBoundedHeight)
              const Expanded(child: photo)
            else
              const AspectRatio(aspectRatio: 4 / 5, child: photo),
            const SizedBox(height: Spacing.md),
            const SkeletonBox(width: 180, height: 22),
            const SizedBox(height: Spacing.sm),
            const SkeletonBox(width: 120),
            const SizedBox(height: Spacing.md),
            const Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.sm,
              children: [
                SkeletonBox(width: 72, height: 28, radius: Radii.pill),
                SkeletonBox(width: 96, height: 28, radius: Radii.pill),
                SkeletonBox(width: 64, height: 28, radius: Radii.pill),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton({required this.rows, required this.square});

  final int rows;
  final bool square;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < rows; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
            child: Row(
              children: [
                square
                    ? const SkeletonBox(width: 72, height: 72, radius: 12)
                    : const SkeletonBox(height: 52, circle: true),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FractionallySizedBox(
                        widthFactor: i.isEven ? 0.55 : 0.4,
                        child: const SkeletonBox(height: 16),
                      ),
                      const SizedBox(height: Spacing.sm),
                      FractionallySizedBox(
                        widthFactor: i.isEven ? 0.85 : 0.7,
                        child: const SkeletonBox(height: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
