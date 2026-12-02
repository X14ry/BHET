import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/check_success.dart';

/// "You're ready" (Figma): the teal check, a short welcome, three safety
/// reminders and "Start discovering". Shown once, after the last setup step.
class ReadyScreen extends StatelessWidget {
  const ReadyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Spacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: Spacing.maxContentWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: CheckSuccess(
                      size: 140,
                      semanticLabel: 'Profile complete',
                    ),
                  ),
                  const SizedBox(height: Spacing.lg),
                  Semantics(
                    header: true,
                    child: Text(
                      S.readyTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                  const SizedBox(height: Spacing.sm),
                  Text(
                    S.readyBody,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Spacing.lg),
                  BhetCard(
                    child: Column(
                      children: [
                        for (final (i, tip) in S.readyTips.indexed) ...[
                          if (i > 0) const SizedBox(height: Spacing.sm + 4),
                          Row(
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                color: scheme.secondary,
                                size: 22,
                              ),
                              const SizedBox(width: Spacing.sm + 4),
                              Expanded(
                                child: Text(
                                  tip,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: Spacing.xl),
                  BhetButton.primary(
                    label: S.startDiscovering,
                    icon: Icons.explore_rounded,
                    onPressed: () => context.go(AppRoutes.discover),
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
