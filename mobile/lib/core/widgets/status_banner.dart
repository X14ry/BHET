import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../theme/spacing.dart';

enum StatusKind { info, success, warning, error }

/// Inline message with icon + text + colour (never colour alone), announced
/// to screen readers when it appears.
class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key, required this.kind, required this.message});

  final StatusKind kind;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = theme.extension<StatusColors>() ?? StatusColors.light;
    final (background, foreground, icon, label) = switch (kind) {
      StatusKind.info => (
        status.info,
        status.onInfo,
        Icons.info_outline,
        'Information',
      ),
      StatusKind.success => (
        status.success,
        status.onSuccess,
        Icons.check_circle_outline,
        'Success',
      ),
      StatusKind.warning => (
        status.warning,
        status.onWarning,
        Icons.warning_amber_outlined,
        'Warning',
      ),
      StatusKind.error => (
        theme.colorScheme.errorContainer,
        theme.colorScheme.onErrorContainer,
        Icons.error_outline,
        'Error',
      ),
    };
    return Semantics(
      liveRegion: true,
      label: '$label: $message',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Spacing.md),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: foreground),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
