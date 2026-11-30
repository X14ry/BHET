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
import '../../../connections/providers/connections_providers.dart';
import '../../../safety/providers/trusted_contacts_providers.dart';
import '../../data/models/meetup_models.dart';
import '../../providers/meetups_providers.dart';
import '../widgets/meetup_widgets.dart';
import '../widgets/share_plan.dart';

/// One plan: where, when, with whom, and the buttons the server allows.
class MeetupDetailScreen extends ConsumerWidget {
  const MeetupDetailScreen({super.key, required this.meetupId});

  final int meetupId;

  Future<void> _act(
    BuildContext context,
    WidgetRef ref,
    Meetup plan,
    MeetupAction action,
  ) async {
    if (action == MeetupAction.cancel) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text(S.cancelPlanQuestion),
          content: const Text(S.cancelPlanBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text(S.keepPlan),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text(S.cancelPlan),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    final actor = ref.read(meetupActorProvider.notifier);
    final updated = await actor.act(plan, action);
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      updated == null
          ? actor.error?.message ?? S.unknownError
          : switch (action) {
              MeetupAction.accept => S.accepted,
              MeetupAction.decline => S.declined,
              MeetupAction.cancel => S.cancelled,
              MeetupAction.complete => S.completed,
            },
    );
  }

  Future<void> _proposeChange(BuildContext context, Meetup plan) async {
    final replacement = await context.push<Meetup>(
      AppRoutes.planMeetup(plan.connectionId, replaces: plan.id),
    );
    if (replacement != null && context.mounted) {
      context.pushReplacement(AppRoutes.meetup(replacement.id));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meetup = ref.watch(meetupProvider(meetupId));
    return Scaffold(
      appBar: AppBar(title: const Text(S.meetupTitle)),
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
    final venue = plan.venue;
    final other =
        plan.otherName ??
        ref
            .watch(connectionDetailProvider(plan.connectionId))
            .value
            ?.otherUser
            .displayName;
    final busy = ref.watch(meetupActorProvider).isLoading;
    final sharing = ref.watch(planSharerProvider).isLoading;
    final contacts = plan.status == MeetupStatus.accepted
        ? ref.watch(trustedContactsProvider).value
        : null;
    final error = ref.watch(meetupActorProvider).error;

    return FormPage(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(venueIcon(venue.category), size: 40),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      venue.name,
                      style: theme.textTheme.headlineSmall,
                    ),
                  ),
                  Text('${venue.area.label} · ${venue.category.label}'),
                ],
              ),
            ),
          ],
        ),
        if (venue.publicNote != null) ...[
          const SizedBox(height: Spacing.sm),
          Text(venue.publicNote!),
        ],
        const SizedBox(height: Spacing.md),
        Text(meetupTime(plan.scheduledAt), style: theme.textTheme.titleLarge),
        if (other != null) Text(S.meetupWith(other)),
        const SizedBox(height: Spacing.sm),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            MeetupStatusChip(status: plan.status),
            if (plan.awaitingMyAnswer)
              const Text(S.theyProposed)
            else if (plan.status == MeetupStatus.proposed && plan.proposedByMe)
              const Text(S.waitingForAnswer),
          ],
        ),
        if (plan.note != null && plan.note!.isNotEmpty) ...[
          const SizedBox(height: Spacing.md),
          Text(S.meetupNote, style: theme.textTheme.titleSmall),
          Text(plan.note!),
        ],
        const SizedBox(height: Spacing.md),
        const StatusBanner(
          kind: StatusKind.info,
          message: S.exactLocationNeverShared,
        ),
        const SizedBox(height: Spacing.lg),
        if (plan.status == MeetupStatus.accepted &&
            plan.can(MeetupAction.complete)) ...[
          const StatusBanner(kind: StatusKind.info, message: S.checkinDue),
          const SizedBox(height: Spacing.sm),
          OutlinedButton.icon(
            onPressed: () => context.push(AppRoutes.safetyHelp(plan.id)),
            icon: const Icon(Icons.sos_outlined),
            label: const Text(S.needHelp),
          ),
          const SizedBox(height: Spacing.md),
        ],
        ApiErrorBanner(error: error),
        if (plan.can(MeetupAction.accept)) ...[
          PrimaryButton(
            label: S.accept,
            isLoading: busy,
            onPressed: () => _act(context, ref, plan, MeetupAction.accept),
          ),
          const SizedBox(height: Spacing.sm),
          OutlinedButton(
            onPressed: busy ? null : () => _proposeChange(context, plan),
            child: const Text(S.proposeChange),
          ),
          const SizedBox(height: Spacing.sm),
        ],
        if (plan.can(MeetupAction.decline)) ...[
          OutlinedButton(
            onPressed: busy
                ? null
                : () => _act(context, ref, plan, MeetupAction.decline),
            child: const Text(S.decline),
          ),
          const SizedBox(height: Spacing.sm),
        ],
        if (plan.status == MeetupStatus.accepted) ...[
          PrimaryButton(
            label: S.shareMyPlan,
            isLoading: sharing,
            onPressed: () => sharePlan(context, ref, plan.id),
          ),
          const SizedBox(height: Spacing.xs),
          const Text(S.shareWithTrusted),
          if (contacts != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: Spacing.xs),
              child: Text(
                contacts.isEmpty
                    ? S.noTrustedContacts
                    : S.suggestedContacts(
                        contacts
                            .map((c) => '${c.name} (${c.reach})')
                            .join(', '),
                      ),
                style: theme.textTheme.bodySmall,
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => context.push(AppRoutes.trustedContacts),
                child: const Text(S.manageTrustedContacts),
              ),
            ),
          ],
          const SizedBox(height: Spacing.md),
        ],
        if (plan.can(MeetupAction.complete)) ...[
          OutlinedButton(
            onPressed: busy
                ? null
                : () => _act(context, ref, plan, MeetupAction.complete),
            child: const Text(S.markCompleted),
          ),
          const SizedBox(height: Spacing.sm),
        ],
        if (plan.can(MeetupAction.cancel))
          TextButton(
            onPressed: busy
                ? null
                : () => _act(context, ref, plan, MeetupAction.cancel),
            child: Text(
              plan.status == MeetupStatus.proposed ? S.withdraw : S.cancelPlan,
            ),
          ),
        if (plan.status.isOpen) ...[
          const SizedBox(height: Spacing.sm),
          TextButton.icon(
            onPressed: () =>
                context.go(AppRoutes.connectionDetail(plan.connectionId)),
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text(S.openChat),
          ),
        ],
      ],
    );
  }
}
