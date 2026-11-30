import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../providers/notification_providers.dart';

/// Explains notifications before the system prompt appears. Shown only
/// while the phone blocks BHET's notifications and the user has not said
/// "Not now".
class NotificationPrompt extends ConsumerWidget {
  const NotificationPrompt({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowed = ref.watch(notificationPermissionProvider).value;
    final dismissed = ref.watch(notificationPromptDismissedProvider).value;
    if (allowed != false || dismissed != false) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: Spacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(Spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      S.notificationPromptTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            const Text(S.notificationPromptBody),
            const SizedBox(height: Spacing.sm),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: Spacing.sm,
              children: [
                TextButton(
                  onPressed: () => ref
                      .read(notificationPromptDismissedProvider.notifier)
                      .dismiss(),
                  child: const Text(S.notNow),
                ),
                FilledButton(
                  onPressed: () => requestNotificationPermission(ref),
                  child: const Text(S.allowNotifications),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
