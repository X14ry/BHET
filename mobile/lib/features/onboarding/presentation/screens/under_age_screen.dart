import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';

/// Stop screen for under-18s. There is deliberately no way forward to registration.
class UnderAgeScreen extends StatelessWidget {
  const UnderAgeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(S.appName),
      ),
      body: FormPage(
        children: [
          const SizedBox(height: Spacing.xl),
          Icon(
            Icons.do_not_disturb_on_outlined,
            size: 72,
            color: theme.colorScheme.error,
          ),
          const SizedBox(height: Spacing.lg),
          Semantics(
            header: true,
            child: Text(
              S.underAgeTitle,
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: Spacing.md),
          const Text(S.underAgeBody, textAlign: TextAlign.center),
          const SizedBox(height: Spacing.xl),
          OutlinedButton(
            onPressed: () => context.go(AppRoutes.welcome),
            child: const Text(S.backToStart),
          ),
        ],
      ),
    );
  }
}
