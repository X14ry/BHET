import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../data/models/meetup_models.dart';
import '../../providers/meetups_providers.dart';
import '../widgets/meetup_widgets.dart';

/// Safety check-in, opened by the server's `meetup:checkin` (60 minutes
/// after an accepted meetup starts), its push, or the Plans tab. The user
/// marks the meetup completed, or asks for help: safety tips, the
/// emergency number and "Share my plan".
class CheckinScreen extends ConsumerWidget {
  const CheckinScreen({super.key, required this.meetupId});

  final int meetupId;

  void _close(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.plans);
    }
  }

  Future<void> _complete(
    BuildContext context,
    WidgetRef ref,
    Meetup plan,
  ) async {
    final actor = ref.read(meetupActorProvider.notifier);
    final updated = await actor.act(plan, MeetupAction.complete);
    if (!context.mounted || updated == null) return;
    showAppSnackBar(context, S.gladYouAreSafe);
    _close(context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meetup = ref.watch(meetupProvider(meetupId));
    return Scaffold(
      appBar: AppBar(title: const Text(S.safetyCheckin)),
      body: meetup.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView.from(
          error,
          onRetry: () => ref.invalidate(meetupProvider(meetupId)),
        ),
        data: (plan) => _body(context, ref, plan),
      ),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, Meetup plan) {
    final theme = Theme.of(context);
    final actor = ref.watch(meetupActorProvider);
    final canComplete =
        plan.status == MeetupStatus.accepted && plan.can(MeetupAction.complete);
    return FormPage(
      children: [
        Icon(
          Icons.health_and_safety_outlined,
          size: 56,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: Spacing.md),
        Semantics(
          header: true,
          child: Text(
            S.areYouSafe,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium,
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Text(
          S.checkinBody(plan.venue.name, meetupTime(plan.scheduledAt)),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Spacing.md),
        Center(child: MeetupStatusChip(status: plan.status)),
        const SizedBox(height: Spacing.lg),
        ApiErrorBanner(error: actor.error),
        if (canComplete) ...[
          PrimaryButton(
            label: S.imSafe,
            isLoading: actor.isLoading,
            onPressed: () => _complete(context, ref, plan),
          ),
          const SizedBox(height: Spacing.sm),
        ] else ...[
          StatusBanner(
            kind: StatusKind.info,
            message: S.checkinNotOpen(plan.status.label),
          ),
          const SizedBox(height: Spacing.md),
        ],
        OutlinedButton.icon(
          onPressed: () => context.push(AppRoutes.safetyHelp(plan.id)),
          icon: const Icon(Icons.sos_outlined),
          label: const Text(S.needHelp),
        ),
        const SizedBox(height: Spacing.sm),
        TextButton(
          onPressed: () => _close(context),
          child: const Text(S.notNow),
        ),
      ],
    );
  }
}
