import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/entry_page.dart';
import '../../../../core/widgets/link_tile.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../core/widgets/tip_card.dart';
import '../../../meetups/presentation/widgets/share_plan.dart';
import '../../../meetups/providers/meetups_providers.dart';
import '../../../verification/presentation/widgets/verification_link.dart';

/// Safety center (Figma "Safety center"): a red "Need help right now?" card
/// with the emergency numbers, your safety tools (trusted contacts,
/// identity verification, blocked users), the safety tips and how to
/// report.
///
/// With [helpForMeetupId] (from "I need help" in a safety check-in) the
/// title is "Get help", and the help card offers a red "Share my plan" for
/// that meetup and the trusted contacts.
class SafetyCenterScreen extends ConsumerWidget {
  const SafetyCenterScreen({super.key, this.helpForMeetupId});

  final int? helpForMeetupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final meetupId = helpForMeetupId;
    final sharing = ref.watch(planSharerProvider).isLoading;
    return EntryPage(
      eyebrow: S.safetyEyebrow,
      title: meetupId == null ? S.safetyCenter : S.getHelp,
      subtitle: meetupId == null ? S.safetyCenterIntro : S.getHelpShareBody,
      children: [
        TipCard(
          tone: TipTone.danger,
          icon: Icons.emergency_outlined,
          label: meetupId == null ? S.needHelpNow : S.getHelpNow,
          message: S.emergency,
          child: meetupId == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    BhetButton.danger(
                      label: S.shareMyPlan,
                      icon: Icons.ios_share_rounded,
                      isLoading: sharing,
                      onPressed: () => sharePlan(context, ref, meetupId),
                    ),
                    const SizedBox(height: Spacing.sm),
                    BhetButton.outline(
                      label: S.trustedContacts,
                      icon: Icons.contact_phone_outlined,
                      onPressed: () => context.push(AppRoutes.trustedContacts),
                    ),
                  ],
                ),
        ),
        const SectionHeader(title: S.safetyCenterTools),
        LinkGroup(
          children: [
            if (meetupId == null)
              LinkTile(
                icon: Icons.contact_phone_outlined,
                title: S.trustedContacts,
                subtitle: S.trustedContactsSubtitle,
                onTap: () => context.push(AppRoutes.trustedContacts),
              ),
            const VerificationLink(),
            LinkTile(
              icon: Icons.block_rounded,
              title: S.blockedUsers,
              onTap: () => context.push(AppRoutes.blockedUsers),
            ),
          ],
        ),
        const SectionHeader(title: S.safetyTips),
        BhetCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (title, body)) in S.tips.indexed) ...[
                if (i > 0) const Divider(height: Spacing.lg),
                Semantics(
                  header: true,
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  body,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        TipCard(
          icon: Icons.shield_outlined,
          label: S.report,
          message: S.howToReport,
        ),
      ],
    );
  }
}
