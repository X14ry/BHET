import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/entry_page.dart';
import '../../../../core/widgets/link_tile.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../core/widgets/server_address_dialog.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../../auth/providers/auth_controller.dart';
import '../../providers/settings_providers.dart';

/// Settings: your account, Privacy & security and the Safety center,
/// notifications, appearance, about, and log out. Privacy, security and
/// your data live on their own screen ([AppRoutes.privacy]).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final auth = ref.watch(authControllerProvider);
    final pink = Theme.of(context).colorScheme.primary;
    return EntryPage(
      eyebrow: S.settingsEyebrow,
      title: S.settings,
      children: [
        const SectionHeader(title: S.sectionAccount),
        LinkGroup(
          children: [
            LinkTile(
              icon: Icons.edit_outlined,
              title: S.editProfileTitle,
              onTap: () => context.push(AppRoutes.editProfile),
            ),
            LinkTile(
              icon: Icons.tune_rounded,
              title: S.preferencesTitle,
              onTap: () => context.push(AppRoutes.editPreferences),
            ),
          ],
        ),
        const SectionHeader(title: S.safety),
        LinkGroup(
          children: [
            LinkTile(
              icon: Icons.lock_outline_rounded,
              title: S.privacySecurity,
              subtitle: S.privacySecuritySubtitle,
              onTap: () => context.push(AppRoutes.privacy),
            ),
            LinkTile(
              icon: Icons.health_and_safety_outlined,
              title: S.safetyCenter,
              onTap: () => context.push(AppRoutes.safetyCenter),
            ),
          ],
        ),
        const SectionHeader(title: S.notifications),
        LinkGroup(
          children: [
            LinkTile(
              icon: Icons.notifications_outlined,
              title: S.notificationSettings,
              subtitle: S.notificationSettingsSubtitle,
              onTap: () => context.push(AppRoutes.notificationSettings),
            ),
          ],
        ),
        const SectionHeader(title: S.appearance),
        RadioGroup<ThemeMode>(
          groupValue: themeMode,
          onChanged: (mode) {
            if (mode != null) ref.read(themeModeProvider.notifier).set(mode);
          },
          child: LinkGroup(
            children: [
              RadioListTile<ThemeMode>(
                value: ThemeMode.system,
                title: const Text(S.themeSystem),
                secondary: Icon(Icons.brightness_auto_outlined, color: pink),
              ),
              RadioListTile<ThemeMode>(
                value: ThemeMode.light,
                title: const Text(S.themeLight),
                secondary: Icon(Icons.light_mode_outlined, color: pink),
              ),
              RadioListTile<ThemeMode>(
                value: ThemeMode.dark,
                title: const Text(S.themeDark),
                secondary: Icon(Icons.dark_mode_outlined, color: pink),
              ),
            ],
          ),
        ),
        if (auth is AuthSignedIn && auth.user.isAdmin) ...[
          const SectionHeader(title: S.sectionModeration),
          LinkGroup(
            children: [
              LinkTile(
                icon: Icons.admin_panel_settings_outlined,
                title: S.adminPanel,
                subtitle: S.adminPanelHint,
                onTap: () => context.push(AppRoutes.adminPanel),
              ),
            ],
          ),
        ],
        const SectionHeader(title: S.sectionAbout),
        LinkGroup(
          children: [
            LinkTile(
              icon: Icons.info_outline_rounded,
              title: S.aboutTitle,
              onTap: () => context.push(AppRoutes.about),
            ),
            if (AppConfig.canChangeServer)
              LinkTile(
                icon: Icons.dns_outlined,
                title: S.serverAddressTitle,
                subtitle: AppConfig.serverOrigin,
                onTap: () => showServerAddressDialog(context),
              ),
          ],
        ),
        const SizedBox(height: Spacing.lg),
        BhetButton.outline(
          label: S.logOut,
          icon: Icons.logout_rounded,
          onPressed: () => confirmLogout(context, ref),
        ),
      ],
    );
  }
}
