import 'package:flutter/material.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_logo.dart';
import '../../../../core/widgets/state_views.dart';

/// Shown while the saved session is read at start-up: the white BHET mark
/// and word on the pink gradient (Figma "Splash"). It continues the native
/// Android launch screen, which uses the same pink, so the start feels like
/// one step.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final problem = AppConfig.configurationProblem;
    if (problem != null) {
      return Scaffold(
        body: SafeArea(child: ErrorView(message: problem)),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.logoBackground,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: BhetColors.brandGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Spacing.lg),
              child: Semantics(
                label: 'Starting ${S.appName}',
                liveRegion: true,
                excludeSemantics: true,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BhetWordmark(size: 120),
                    SizedBox(height: Spacing.xl),
                    SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
