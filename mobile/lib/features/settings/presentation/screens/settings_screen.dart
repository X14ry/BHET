import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../../profile/providers/profile_providers.dart';
import '../../providers/settings_providers.dart';
import '../widgets/settings_widgets.dart';

/// Everything about the account and this phone in one list: profile,
/// privacy, safety, notifications, appearance, your data, about, log out.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _setShowArea(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    final saver = ref.read(profileSaverProvider.notifier);
    final saved = await saver.saveShowArea(value);
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      saved == null
          ? saver.error?.message ?? S.unknownError
          : (value ? S.showingNeighbourhood : S.showingCityOnly),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meControllerProvider).value;
    final saving = ref.watch(profileSaverProvider).isLoading;
    final themeMode = ref.watch(themeModeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text(S.settings)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.only(bottom: Spacing.xl),
              children: [
                const SettingsSection(S.sectionAccount),
                SettingsLink(
                  icon: Icons.edit_outlined,
                  title: S.editProfileTitle,
                  onTap: () => context.push(AppRoutes.editProfile),
                ),
                SettingsLink(
                  icon: Icons.tune,
                  title: S.preferencesTitle,
                  onTap: () => context.push(AppRoutes.editPreferences),
                ),
                SettingsLink(
                  icon: Icons.password_outlined,
                  title: S.changePassword,
                  onTap: () => context.push(AppRoutes.changePassword),
                ),
                const SettingsSection(S.sectionPrivacy),
                SwitchListTile(
                  secondary: const Icon(Icons.location_city_outlined),
                  title: const Text(S.showArea),
                  subtitle: Text(
                    me?.area == null
                        ? S.showAreaHelp
                        : '${S.showAreaHelp} ${S.othersSee(me!.showArea ? me.area!.label : me.area!.city)}',
                  ),
                  value: me?.showArea ?? true,
                  onChanged: me == null || saving
                      ? null
                      : (value) => _setShowArea(context, ref, value),
                ),
                const ListTile(
                  leading: Icon(Icons.gps_off_outlined),
                  title: Text(S.noGps),
                  subtitle: Text(S.noGpsBody),
                ),
                const SettingsSection(S.safety),
                SettingsLink(
                  icon: Icons.contact_phone_outlined,
                  title: S.trustedContacts,
                  subtitle: S.trustedContactsSubtitle,
                  onTap: () => context.push(AppRoutes.trustedContacts),
                ),
                SettingsLink(
                  icon: Icons.block,
                  title: S.blockedUsers,
                  onTap: () => context.push(AppRoutes.blockedUsers),
                ),
                SettingsLink(
                  icon: Icons.health_and_safety_outlined,
                  title: S.safetyCenter,
                  onTap: () => context.push(AppRoutes.safetyCenter),
                ),
                const SettingsSection(S.notifications),
                SettingsLink(
                  icon: Icons.notifications_outlined,
                  title: S.notificationSettings,
                  subtitle: S.notificationSettingsSubtitle,
                  onTap: () => context.push(AppRoutes.notificationSettings),
                ),
                const SettingsSection(S.appearance),
                RadioGroup<ThemeMode>(
                  groupValue: themeMode,
                  onChanged: (mode) {
                    if (mode != null) {
                      ref.read(themeModeProvider.notifier).set(mode);
                    }
                  },
                  child: const Column(
                    children: [
                      RadioListTile<ThemeMode>(
                        value: ThemeMode.system,
                        title: Text(S.themeSystem),
                        secondary: Icon(Icons.brightness_auto_outlined),
                      ),
                      RadioListTile<ThemeMode>(
                        value: ThemeMode.light,
                        title: Text(S.themeLight),
                        secondary: Icon(Icons.light_mode_outlined),
                      ),
                      RadioListTile<ThemeMode>(
                        value: ThemeMode.dark,
                        title: Text(S.themeDark),
                        secondary: Icon(Icons.dark_mode_outlined),
                      ),
                    ],
                  ),
                ),
                const SettingsSection(S.yourData),
                SettingsLink(
                  icon: Icons.download_outlined,
                  title: S.exportData,
                  subtitle: S.exportDataSubtitle,
                  onTap: () => context.push(AppRoutes.exportData),
                ),
                SettingsLink(
                  icon: Icons.delete_forever_outlined,
                  title: S.deleteAccount,
                  subtitle: S.deleteAccountSubtitle,
                  destructive: true,
                  onTap: () => context.push(AppRoutes.deleteAccount),
                ),
                const SettingsSection(S.sectionAbout),
                SettingsLink(
                  icon: Icons.info_outline,
                  title: S.aboutTitle,
                  onTap: () => context.push(AppRoutes.about),
                ),
                const SizedBox(height: Spacing.lg),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
                  child: OutlinedButton.icon(
                    onPressed: () => confirmLogout(context, ref),
                    icon: const Icon(Icons.logout),
                    label: const Text(S.logOut),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
