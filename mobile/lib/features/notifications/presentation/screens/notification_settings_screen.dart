import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../../core/widgets/section_header.dart';
import '../../data/models/notification_preferences.dart';
import '../../providers/notification_providers.dart';

/// Which notifications BHET may show on this phone, whether the phone
/// allows them, and whether push is available in this build.
class NotificationSettingsScreen extends ConsumerWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(notificationPreferencesProvider);
    final allowed = ref.watch(notificationPermissionProvider).value;
    final pushAvailable = ref.watch(pushAvailableProvider).value ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text(S.notificationSettings)),
      body: preferences.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(notificationPreferencesProvider),
        ),
        data: (prefs) {
          final controller = ref.read(notificationPreferencesProvider.notifier);
          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.only(bottom: Spacing.xl),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    Spacing.md,
                    Spacing.md,
                    Spacing.md,
                    0,
                  ),
                  child: Text(S.notificationsIntro),
                ),
                Padding(
                  padding: const EdgeInsets.all(Spacing.md),
                  child: switch (allowed) {
                    true => const StatusBanner(
                      kind: StatusKind.success,
                      message: S.notificationsAllowed,
                    ),
                    false => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const StatusBanner(
                          kind: StatusKind.warning,
                          message: S.notificationsBlocked,
                        ),
                        const SizedBox(height: Spacing.sm),
                        FilledButton.icon(
                          onPressed: () => requestNotificationPermission(ref),
                          icon: const Icon(Icons.notifications_active_outlined),
                          label: const Text(S.allowNotifications),
                        ),
                        // Android stops showing the prompt after it was
                        // refused twice; then only the phone's settings help.
                        TextButton(
                          onPressed: () async {
                            await ref
                                .read(localNotifierProvider)
                                .openSystemSettings();
                            ref.invalidate(notificationPermissionProvider);
                          },
                          child: const Text(S.openPhoneSettings),
                        ),
                      ],
                    ),
                    null => const SizedBox.shrink(),
                  },
                ),
                const SectionHeader(
                  title: S.pushNotifications,
                  padding: EdgeInsets.fromLTRB(
                    Spacing.md,
                    Spacing.lg,
                    Spacing.md,
                    Spacing.xs,
                  ),
                ),
                if (pushAvailable)
                  SwitchListTile(
                    secondary: const Icon(Icons.cloud_outlined),
                    title: const Text(S.pushNotifications),
                    subtitle: const Text(S.pushNotificationsHelp),
                    value: prefs.push,
                    onChanged: controller.setPush,
                  )
                else
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: Spacing.md),
                    child: StatusBanner(
                      kind: StatusKind.info,
                      message: S.pushUnavailable,
                    ),
                  ),
                const SectionHeader(
                  title: S.notifyMeAbout,
                  padding: EdgeInsets.fromLTRB(
                    Spacing.md,
                    Spacing.lg,
                    Spacing.md,
                    Spacing.xs,
                  ),
                ),
                for (final topic in NotificationTopic.values)
                  SwitchListTile(
                    title: Text(topic.label),
                    subtitle: Text(topic.description),
                    value: prefs.allows(topic),
                    onChanged: (on) => controller.setTopic(topic, on),
                  ),
                if (!prefs.checkins)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: Spacing.md),
                    child: StatusBanner(
                      kind: StatusKind.warning,
                      message: S.checkinsOffWarning,
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.all(Spacing.md),
                  child: Text(S.notificationPrivacy),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
