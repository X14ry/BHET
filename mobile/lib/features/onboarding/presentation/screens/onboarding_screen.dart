import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_logo.dart';
import '../../providers/onboarding_controller.dart';
import '../widgets/welcome_hero.dart';

class _Slide {
  const _Slide(this.icon, this.title, this.body, {this.spoken});
  final IconData? icon;
  final String title;
  final String body;

  /// The title for screen readers, when it differs from what is shown.
  final String? spoken;
}

const _slides = [
  _Slide(null, S.welcomeTitle, S.welcomeBody, spoken: S.welcomeTitleSpoken),
  _Slide(Icons.diversity_3_rounded, S.onboarding1Title, S.onboarding1Body),
  _Slide(Icons.location_off_rounded, S.onboarding2Title, S.onboarding2Body),
  _Slide(Icons.shield_outlined, S.onboarding3Title, S.onboarding3Body),
];

/// Welcome (Figma "Welcome"): a full-bleed photo under a dark fade, the
/// BHET mark, "Meet people. Real people.", then "Get started" and "Log in".
/// Swiping the text shows the three promises (intent, location privacy,
/// safety) that used to be separate onboarding pages.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish(String route) async {
    await ref.read(onboardingControllerProvider.notifier).markSeen();
    if (mounted) context.go(route);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const WelcomeHero(),
          // Dark fade: white text stays readable (AA) on any photo.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x33000000),
                  Color(0x8C000000),
                  Color(0xF2000000),
                ],
                stops: [0, 0.4, 0.75],
              ),
            ),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    Spacing.lg,
                    Spacing.md,
                    Spacing.lg,
                    0,
                  ),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: BhetWordmark(size: 56),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _slides.length,
                    onPageChanged: (page) => setState(() => _page = page),
                    itemBuilder: (context, index) =>
                        _SlideView(slide: _slides[index]),
                  ),
                ),
                _PageDots(count: _slides.length, current: _page),
                Padding(
                  padding: const EdgeInsets.all(Spacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      BhetButton.primary(
                        label: S.getStarted,
                        onPressed: () => _finish(AppRoutes.ageCheck),
                      ),
                      const SizedBox(height: Spacing.sm + 4),
                      Theme(
                        // A white outline on the dark photo.
                        data: theme.copyWith(
                          outlinedButtonTheme: OutlinedButtonThemeData(
                            style: theme.outlinedButtonTheme.style?.copyWith(
                              backgroundColor: const WidgetStatePropertyAll(
                                Colors.transparent,
                              ),
                              foregroundColor: const WidgetStatePropertyAll(
                                Colors.white,
                              ),
                              side: const WidgetStatePropertyAll(
                                BorderSide(color: Colors.white, width: 1.5),
                              ),
                            ),
                          ),
                        ),
                        child: BhetButton.outline(
                          label: S.logIn,
                          onPressed: () => _finish(AppRoutes.login),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});

  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
        child: ConstrainedBox(
          // Text sits at the bottom, just above the dots, like the design.
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (slide.icon != null) ...[
                ExcludeSemantics(
                  child: Container(
                    padding: const EdgeInsets.all(Spacing.sm + 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(slide.icon, color: Colors.white, size: 32),
                  ),
                ),
                const SizedBox(height: Spacing.md),
              ],
              Semantics(
                header: true,
                label: slide.spoken,
                excludeSemantics: slide.spoken != null,
                child: Text(
                  slide.title,
                  style:
                      (slide.icon == null
                              ? theme.textTheme.displaySmall
                              : theme.textTheme.headlineSmall)
                          ?.copyWith(color: Colors.white),
                ),
              ),
              const SizedBox(height: Spacing.sm + 4),
              Text(
                slide.body,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
              const SizedBox(height: Spacing.md),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.current});

  final int count;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: S.pageOf(current + 1, count),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
        child: Row(
          children: [
            for (var i = 0; i < count; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.only(right: Spacing.xs + 2),
                // Size AND colour change, so the current page isn't shown
                // by colour alone.
                width: i == current ? 24 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: i == current
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.4),
                  borderRadius: Radii.pillAll,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
