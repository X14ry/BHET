import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_logo.dart';
import '../../../../core/widgets/form_widgets.dart';

/// What BHET is, how it protects privacy, and what this MVP does not do.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(S.aboutTitle)),
      body: FormPage(
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(Spacing.md),
              decoration: BoxDecoration(
                color: AppColors.logoBackground,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const BhetLogo(size: 88, color: Colors.white),
            ),
          ),
          const SizedBox(height: Spacing.md),
          Semantics(
            header: true,
            child: Text(
              S.appName,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium,
            ),
          ),
          const Text(S.tagline, textAlign: TextAlign.center),
          const SizedBox(height: Spacing.lg),
          for (final (title, body) in S.aboutSections) ...[
            Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: Spacing.xs),
            Text(body),
            const SizedBox(height: Spacing.md),
          ],
          OutlinedButton.icon(
            onPressed: () => context.push(AppRoutes.safetyCenter),
            icon: const Icon(Icons.health_and_safety_outlined),
            label: const Text(S.safetyCenter),
          ),
          const SizedBox(height: Spacing.md),
          Text(
            S.universityProject,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: Spacing.xs),
          Text(
            S.demoPhotoCredit,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
