import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_chip.dart';
import '../../../../core/widgets/chat_list_tile.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/intention_badge.dart';
import '../../../../core/widgets/link_tile.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/page_header.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../../activities/providers/activities_providers.dart';
import '../../../notifications/providers/notification_feed_providers.dart';
import '../../providers/profile_providers.dart';

/// "Profile" tab (Figma "Your profile"): your photo, name, area, bio and
/// interests as others see them, a pink "Edit profile" button, then
/// Notifications, match filters, safety, privacy, settings and log out.
class ProfileTabScreen extends ConsumerWidget {
  const ProfileTabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meControllerProvider);
    final unread = ref.watch(unreadNotificationsProvider);
    final wallet = ref.watch(walletProvider).value;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: S.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(AppRoutes.settings),
          ),
          const SizedBox(width: Spacing.xs),
        ],
      ),
      body: me.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorState.from(
          error,
          onRetry: () => ref.read(meControllerProvider.notifier).reload(),
        ),
        data: (profile) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          final name = profile.displayName ?? S.notSet;
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(notificationFeedProvider);
              await ref.read(meControllerProvider.notifier).reload();
            },
            // A column, not a lazy list: the page is short, and every row
            // exists for screen readers and tests.
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                Spacing.lg,
                Spacing.sm,
                Spacing.lg,
                Spacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PageHeader(
                    eyebrow: S.profileEyebrow,
                    title: S.yourProfile,
                  ),
                  const SizedBox(height: Spacing.lg),
                  Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.primary, width: 3),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: UserAvatar(
                          name: name,
                          photoUrl: profile.photos.isEmpty
                              ? null
                              : profile.photos.first.url,
                          radius: 56,
                        ),
                      ),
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
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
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
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    profile.email,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (!profile.profileComplete) ...[
                    const SizedBox(height: Spacing.md),
                    const StatusBanner(
                      kind: StatusKind.warning,
                      message: S.profileHidden,
                    ),
                  ],
                  if (profile.bio != null) ...[
                    const SizedBox(height: Spacing.md),
                    Text(
                      profile.bio!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ],
                  if (profile.interests.isNotEmpty) ...[
                    const SizedBox(height: Spacing.md),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: Spacing.sm,
                      runSpacing: Spacing.sm,
                      children: [
                        for (final i in profile.interests)
                          BhetTag(label: i.name),
                      ],
                    ),
                  ],
                  const SizedBox(height: Spacing.lg),
                  BhetButton.primary(
                    label: S.editProfileTitle,
                    icon: Icons.edit_outlined,
                    onPressed: () => context.push(AppRoutes.editProfile),
                  ),
                  const SizedBox(height: Spacing.lg),
                  LinkGroup(
                    children: [
                      LinkTile(
                        icon: Icons.notifications_outlined,
                        title: S.notifications,
                        subtitle: unread > 0
                            ? S.unreadNotifications(unread)
                            : null,
                        trailing: unread > 0
                            ? UnreadBadge(count: unread)
                            : null,
                        onTap: () => context.push(AppRoutes.notifications),
                      ),
                      LinkTile(
                        icon: Icons.account_balance_wallet_outlined,
                        title: S.wallet,
                        subtitle: wallet == null
                            ? null
                            : S.walletBalance(wallet.balanceNpr),
                        onTap: () => context.push(AppRoutes.wallet),
                      ),
                      LinkTile(
                        icon: Icons.tune_rounded,
                        title: S.preferencesTitle,
                        onTap: () => context.push(AppRoutes.editPreferences),
                      ),
                      LinkTile(
                        icon: Icons.health_and_safety_outlined,
                        title: S.safetyCenter,
                        onTap: () => context.push(AppRoutes.safetyCenter),
                      ),
                      LinkTile(
                        icon: Icons.lock_outline_rounded,
                        title: S.privacySecurity,
                        onTap: () => context.push(AppRoutes.privacy),
                      ),
                      LinkTile(
                        icon: Icons.settings_outlined,
                        title: S.settings,
                        onTap: () => context.push(AppRoutes.settings),
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.md),
                  LinkGroup(
                    children: [
                      LinkTile(
                        icon: Icons.logout_rounded,
                        title: S.logOut,
                        destructive: true,
                        trailing: const SizedBox.shrink(),
                        onTap: () => confirmLogout(context, ref),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
