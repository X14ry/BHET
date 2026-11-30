import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/intention_badge.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../providers/profile_providers.dart';

/// "Profile" tab: how others see you, plus edit, preferences, settings,
/// the Safety Center and log out.
class ProfileTabScreen extends ConsumerWidget {
  const ProfileTabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text(S.myProfile),
        actions: [
          IconButton(
            tooltip: S.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(AppRoutes.settings),
          ),
        ],
      ),
      body: me.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.read(meControllerProvider.notifier).reload(),
        ),
        data: (profile) {
          final theme = Theme.of(context);
          final name = profile.displayName ?? S.notSet;
          return RefreshIndicator(
            onRefresh: () => ref.read(meControllerProvider.notifier).reload(),
            child: FormPage(
              children: [
                Center(
                  child: UserAvatar(
                    name: name,
                    photoUrl: profile.photos.isEmpty
                        ? null
                        : profile.photos.first.url,
                    radius: 56,
                  ),
                ),
                const SizedBox(height: Spacing.md),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '$name, ${profile.age}',
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    if (profile.intention != null)
                      IntentionBadge(intention: profile.intention!),
                  ],
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  profile.area == null
                      ? S.notSet
                      : (profile.showArea
                            ? profile.area!.label
                            : profile.area!.city),
                  textAlign: TextAlign.center,
                ),
                Text(
                  profile.email,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
                if (!profile.profileComplete) ...[
                  const SizedBox(height: Spacing.md),
                  const StatusBanner(
                    kind: StatusKind.warning,
                    message: S.profileHidden,
                  ),
                ],
                if (profile.interests.isNotEmpty) ...[
                  const SizedBox(height: Spacing.lg),
                  Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.sm,
                    children: [
                      for (final i in profile.interests)
                        Chip(label: Text(i.name)),
                    ],
                  ),
                ],
                if (profile.bio != null) ...[
                  const SizedBox(height: Spacing.md),
                  Text(profile.bio!),
                ],
                const SizedBox(height: Spacing.xl),
                OutlinedButton.icon(
                  onPressed: () => context.push(AppRoutes.editProfile),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text(S.editProfileTitle),
                ),
                const SizedBox(height: Spacing.sm),
                OutlinedButton.icon(
                  onPressed: () => context.push(AppRoutes.editPreferences),
                  icon: const Icon(Icons.tune),
                  label: const Text(S.preferencesTitle),
                ),
                const SizedBox(height: Spacing.sm),
                OutlinedButton.icon(
                  onPressed: () => context.push(AppRoutes.settings),
                  icon: const Icon(Icons.settings_outlined),
                  label: const Text(S.settings),
                ),
                const SizedBox(height: Spacing.sm),
                OutlinedButton.icon(
                  onPressed: () => context.push(AppRoutes.safetyCenter),
                  icon: const Icon(Icons.health_and_safety_outlined),
                  label: const Text(S.safetyCenter),
                ),
                const SizedBox(height: Spacing.sm),
                PrimaryButton(
                  label: S.logOut,
                  onPressed: () => confirmLogout(context, ref),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
