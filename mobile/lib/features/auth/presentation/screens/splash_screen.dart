import 'package:flutter/material.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_logo.dart';
import '../../../../core/widgets/state_views.dart';

/// Shown while the saved session is read at start-up. It continues the
/// native launch screen (same indigo and logo), so the start feels like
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
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.logoBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Spacing.lg),
            child: Semantics(
              label: 'Starting ${S.appName}',
              liveRegion: true,
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const BhetLogo(size: 120),
                  const SizedBox(height: Spacing.md),
                  Text(
                    S.appName,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: Spacing.lg),
                  const SizedBox.square(
                    dimension: 28,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
