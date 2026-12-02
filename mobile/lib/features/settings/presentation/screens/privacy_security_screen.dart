import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/entry_page.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/link_tile.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../profile/providers/profile_providers.dart';
import '../../../verification/presentation/widgets/verification_link.dart';

/// Privacy & security (Figma "Privacy & security"): what others see of your
/// area, your password, identity verification, trusted contacts, blocked
/// users, and your data (export, delete). Every row has a pink icon; Delete
/// account is red.
class PrivacySecurityScreen extends ConsumerWidget {
  const PrivacySecurityScreen({super.key});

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
    final pink = Theme.of(context).colorScheme.primary;
    return EntryPage(
      eyebrow: S.settings,
      title: S.privacySecurity,
      subtitle: S.privacyIntro,
      children: [
        const SectionHeader(title: S.sectionPrivacy),
        LinkGroup(
          children: [
            SwitchListTile(
              secondary: Icon(Icons.location_city_outlined, color: pink),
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
            ListTile(
              leading: Icon(Icons.gps_off_outlined, color: pink),
              title: const Text(S.noGps),
              subtitle: const Text(S.noGpsBody),
            ),
          ],
        ),
        const SectionHeader(title: S.sectionSecurity),
        LinkGroup(
          children: [
            LinkTile(
              icon: Icons.password_rounded,
              title: S.changePassword,
              onTap: () => context.push(AppRoutes.changePassword),
            ),
            const VerificationLink(),
            LinkTile(
              icon: Icons.contact_phone_outlined,
              title: S.trustedContacts,
              subtitle: S.trustedContactsSubtitle,
              onTap: () => context.push(AppRoutes.trustedContacts),
            ),
            LinkTile(
              icon: Icons.block_rounded,
              title: S.blockedUsers,
              onTap: () => context.push(AppRoutes.blockedUsers),
            ),
          ],
        ),
        const SectionHeader(title: S.yourData),
        LinkGroup(
          children: [
            LinkTile(
              icon: Icons.download_outlined,
              title: S.exportData,
              subtitle: S.exportDataSubtitle,
              onTap: () => context.push(AppRoutes.exportData),
            ),
            LinkTile(
              icon: Icons.delete_forever_outlined,
              title: S.deleteAccount,
              subtitle: S.deleteAccountSubtitle,
              destructive: true,
              onTap: () => context.push(AppRoutes.deleteAccount),
            ),
          ],
        ),
      ],
    );
  }
}
