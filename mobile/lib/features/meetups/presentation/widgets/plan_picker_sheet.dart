import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/network_photo.dart';
import '../../../connections/providers/connections_providers.dart';

/// The pink button in the middle of the bottom bar: "Who do you want to
/// meet?" lists your connections; picking one opens Plan a meetup with
/// them. Without connections it points back to Discover.
Future<void> showPlanPicker(BuildContext context) {
  final router = GoRouter.of(context);
  return showModalBottomSheet<void>(
    context: context,
    // Above the bottom bar, and not inside one tab's history (which pauses
    // when another tab opens).
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _PlanPicker(
      onPick: (connectionId) {
        Navigator.pop(context);
        router.push(AppRoutes.planMeetup(connectionId));
      },
      onDiscover: () {
        Navigator.pop(context);
        router.go(AppRoutes.discover);
      },
    ),
  );
}

class _PlanPicker extends ConsumerWidget {
  const _PlanPicker({required this.onPick, required this.onDiscover});

  final ValueChanged<int> onPick;
  final VoidCallback onDiscover;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final connections = ref.watch(connectionsProvider);
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: constraints.maxHeight * 0.75),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: Spacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          S.planWithWho,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: Spacing.xs),
                      Text(
                        S.planWithWhoBody,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                ...connections.when(
                  loading: () => const [
                    Padding(
                      padding: EdgeInsets.all(Spacing.xl),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                  error: (error, _) => [
                    ErrorState.from(
                      error,
                      onRetry: () => ref.invalidate(connectionsProvider),
                    ),
                  ],
                  data: (items) => items.isEmpty
                      ? [
                          const EmptyState(
                            icon: Icons.people_outline_rounded,
                            title: S.noOneToPlan,
                            message: S.noOneToPlanBody,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.lg,
                            ),
                            child: BhetButton.primary(
                              label: S.keepDiscovering,
                              onPressed: onDiscover,
                            ),
                          ),
                        ]
                      : [
                          for (final c in items)
                            ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: Spacing.lg,
                              ),
                              leading: UserAvatar(
                                name: c.otherUser.displayName,
                                photoUrl: c.otherUser.photoUrl,
                                radius: 22,
                              ),
                              title: Text(c.otherUser.displayName),
                              subtitle: Text(c.intention.label),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => onPick(c.id),
                            ),
                        ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
