import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Page transitions.
///
/// Android: the new screen slides in a little from the right while it
/// fades in, and the old one drifts a little to the left (a shared-axis
/// motion). iOS keeps the native swipe-back transition.
/// With animations turned off in the phone's settings, screens change at
/// once.
abstract final class BhetTransitions {
  static const duration = Duration(milliseconds: 300);

  static const theme = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: BhetPageTransitionsBuilder(),
      TargetPlatform.fuchsia: BhetPageTransitionsBuilder(),
      TargetPlatform.windows: BhetPageTransitionsBuilder(),
      TargetPlatform.linux: BhetPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
    },
  );

  /// The page for an ordinary screen: a [MaterialPage], so [theme] above
  /// runs and photos fly (heroes need a route with a duration).
  ///
  /// Every route builds its page with this instead of go_router's
  /// `builder:`. go_router 18 looks for the `MaterialApp` of the separate
  /// material_ui package; it doesn't recognise Flutter's own `MaterialApp`,
  /// so it falls back to pages with no transition at all.
  static Page<void> page(GoRouterState state, Widget child) {
    return MaterialPage<void>(
      key: state.pageKey,
      name: state.name ?? state.path,
      arguments: {...state.pathParameters, ...state.uri.queryParameters},
      restorationId: state.pageKey.value,
      child: child,
    );
  }

  /// A page that appears at once: the Explore / Bookings / Plans switcher
  /// at the top of the Activities tab behaves like tabs, not like a new
  /// screen.
  static Page<void> instant(GoRouterState state, Widget child) {
    return NoTransitionPage<void>(
      key: state.pageKey,
      name: state.name ?? state.path,
      restorationId: state.pageKey.value,
      child: child,
    );
  }

  /// A go_router page that fades and grows in (celebration screens:
  /// "It's mutual", "You're ready", "Booking confirmed").
  static Page<void> fadeScale(GoRouterState state, Widget child) {
    return CustomTransitionPage<void>(
      key: state.pageKey,
      name: state.name,
      arguments: state.extra,
      transitionDuration: const Duration(milliseconds: 350),
      reverseTransitionDuration: duration,
      child: child,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }
}

/// The Android shared-axis (horizontal) transition; see [BhetTransitions].
class BhetPageTransitionsBuilder extends PageTransitionsBuilder {
  const BhetPageTransitionsBuilder();

  @override
  Duration get transitionDuration => BhetTransitions.duration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return _SharedAxisTransition(
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

class _SharedAxisTransition extends StatelessWidget {
  const _SharedAxisTransition({
    required this.animation,
    required this.secondaryAnimation,
    required this.child,
  });

  final Animation<double> animation;
  final Animation<double> secondaryAnimation;
  final Widget child;

  static final _enterSlide = Tween<Offset>(
    begin: const Offset(0.12, 0),
    end: Offset.zero,
  ).chain(CurveTween(curve: Curves.easeOutCubic));

  static final _exitSlide = Tween<Offset>(
    begin: Offset.zero,
    end: const Offset(-0.06, 0),
  ).chain(CurveTween(curve: Curves.easeInOutCubic));

  // The new page fades in over the old one during the first two thirds.
  static final _enterFade = CurveTween(
    curve: const Interval(0, 0.66, curve: Curves.easeOut),
  );

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: secondaryAnimation.drive(_exitSlide),
      child: SlideTransition(
        position: animation.drive(_enterSlide),
        child: FadeTransition(
          opacity: animation.drive(_enterFade),
          child: child,
        ),
      ),
    );
  }
}
