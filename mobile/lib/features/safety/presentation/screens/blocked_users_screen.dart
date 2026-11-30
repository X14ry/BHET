import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../../core/widgets/state_views.dart';
import '../../data/models/safety_models.dart';
import '../../providers/safety_providers.dart';

/// Everyone the user blocked, with Unblock (asks first).
class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});

  Future<void> _unblock(
    BuildContext context,
    WidgetRef ref,
    BlockedUser user,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(S.unblockQuestion(user.displayName)),
        content: const Text(S.unblockBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(S.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(S.unblock),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final actions = ref.read(safetyActionsProvider.notifier);
    final done = await actions.unblock(user.userId);
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      done == true
          ? S.unblocked(user.displayName)
          : actions.error?.message ?? S.unknownError,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(blockedUsersProvider);
    final busy = ref.watch(safetyActionsProvider).isLoading;
    return Scaffold(
      appBar: AppBar(title: const Text(S.blockedUsers)),
      body: blocked.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(blockedUsersProvider),
        ),
        data: (users) => users.isEmpty
            ? const EmptyView(
                icon: Icons.block,
                title: S.noBlockedUsers,
                message: S.noBlockedUsersBody,
              )
            : ListView.separated(
                itemCount: users.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final user = users[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.md,
                      vertical: Spacing.sm,
                    ),
                    child: Wrap(
                      spacing: Spacing.md,
                      runSpacing: Spacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            UserAvatar(name: user.displayName),
                            const SizedBox(width: Spacing.md),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    user.displayName,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                  Text(
                                    S.blockedOn(
                                      DateFormat.yMMMd().format(
                                        user.blockedAt.toLocal(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => _unblock(context, ref, user),
                          child: Semantics(
                            label: '${S.unblock} ${user.displayName}',
                            excludeSemantics: true,
                            child: const Text(S.unblock),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
