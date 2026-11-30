import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../meetups/presentation/widgets/share_plan.dart';
import '../../../meetups/providers/meetups_providers.dart';

/// Safety tips, the emergency number, and where to report or block.
///
/// With [helpForMeetupId] (from "I need help" in a safety check-in) the
/// emergency number and "Share my plan" for that meetup come first.
class SafetyCenterScreen extends ConsumerWidget {
  const SafetyCenterScreen({super.key, this.helpForMeetupId});

  final int? helpForMeetupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final meetupId = helpForMeetupId;
    final sharing = ref.watch(planSharerProvider).isLoading;
    return Scaffold(
      appBar: AppBar(
        title: Text(meetupId == null ? S.safetyCenter : S.getHelp),
      ),
      body: FormPage(
        children: [
          if (meetupId != null) ...[
            Semantics(
              header: true,
              child: Text(S.getHelpNow, style: theme.textTheme.headlineSmall),
            ),
            const SizedBox(height: Spacing.sm),
            const StatusBanner(kind: StatusKind.warning, message: S.emergency),
            const SizedBox(height: Spacing.md),
            const Text(S.getHelpShareBody),
            const SizedBox(height: Spacing.sm),
            PrimaryButton(
              label: S.shareMyPlan,
              isLoading: sharing,
              onPressed: () => sharePlan(context, ref, meetupId),
            ),
            const SizedBox(height: Spacing.sm),
            OutlinedButton.icon(
              onPressed: () => context.push(AppRoutes.trustedContacts),
              icon: const Icon(Icons.contact_phone_outlined),
              label: const Text(S.trustedContacts),
            ),
            const SizedBox(height: Spacing.lg),
            const Divider(),
            const SizedBox(height: Spacing.md),
            Text(S.safetyTips, style: theme.textTheme.titleLarge),
            const SizedBox(height: Spacing.md),
          ] else ...[
            const Text(S.safetyCenterIntro),
            const SizedBox(height: Spacing.md),
            const StatusBanner(kind: StatusKind.warning, message: S.emergency),
            const SizedBox(height: Spacing.md),
          ],
          for (final (title, body) in S.tips) ...[
            Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleMedium),
            ),
            const SizedBox(height: Spacing.xs),
            Text(body),
            const SizedBox(height: Spacing.md),
          ],
          const Divider(),
          const SizedBox(height: Spacing.sm),
          const Text(S.howToReport),
          const SizedBox(height: Spacing.md),
          if (meetupId == null) ...[
            OutlinedButton.icon(
              onPressed: () => context.push(AppRoutes.trustedContacts),
              icon: const Icon(Icons.contact_phone_outlined),
              label: const Text(S.trustedContacts),
            ),
            const SizedBox(height: Spacing.sm),
          ],
          OutlinedButton.icon(
            onPressed: () => context.push(AppRoutes.blockedUsers),
            icon: const Icon(Icons.block),
            label: const Text(S.blockedUsers),
          ),
        ],
      ),
    );
  }
}
