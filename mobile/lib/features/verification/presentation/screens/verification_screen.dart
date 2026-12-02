import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/checklist_tile.dart';
import '../../../../core/widgets/entry_page.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/link_tile.dart';
import '../../../../core/widgets/status_badge.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../data/models/identity_verification.dart';
import '../../providers/verification_providers.dart';

/// Identity verification (Figma "Identity verification"). **Demo only**, and
/// labelled so on screen: the two steps (selfie, photo ID) are confirmed with
/// a tap, nothing is photographed or uploaded, and a moderator sets the
/// result on the server.
class VerificationScreen extends ConsumerWidget {
  const VerificationScreen({super.key});

  Future<void> _completeStep(
    BuildContext context,
    WidgetRef ref,
    VerificationStep step,
    String title,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(S.stepConfirmTitle(title)),
        content: const Text(S.stepConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(S.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(S.markDone),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(verificationActionsProvider.notifier).completeStep(step);
  }

  Future<void> _submit(BuildContext context, WidgetRef ref) async {
    final result = await ref
        .read(verificationActionsProvider.notifier)
        .submit();
    if (result != null && context.mounted) {
      showAppSnackBar(context, S.verificationSubmitted);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final verification = ref.watch(identityVerificationProvider);
    final actions = ref.watch(verificationActionsProvider);
    return EntryPage(
      eyebrow: S.verificationEyebrow,
      title: S.identityVerification,
      subtitle: S.verificationIntro,
      children: [
        const StatusBanner(kind: StatusKind.info, message: S.verificationDemo),
        const SizedBox(height: Spacing.lg),
        ...verification.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          loading: () => const [
            Padding(
              padding: EdgeInsets.all(Spacing.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (error, _) => [
            ErrorState.from(
              error,
              onRetry: () => ref.invalidate(identityVerificationProvider),
            ),
          ],
          data: (v) => _content(context, ref, v, actions),
        ),
      ],
    );
  }

  List<Widget> _content(
    BuildContext context,
    WidgetRef ref,
    IdentityVerification v,
    AsyncValue<IdentityVerification?> actions,
  ) {
    final busy = actions.isLoading;
    final editable = v.status.isEditable && !busy;
    final (badge, note) = switch (v.status) {
      VerificationStatus.notStarted => (const StatusBadge.notVerified(), null),
      VerificationStatus.pending => (
        const StatusBadge.pending(),
        const StatusBanner(
          kind: StatusKind.info,
          message: S.verificationPendingBody,
        ),
      ),
      VerificationStatus.verified => (
        const StatusBadge.verified(),
        const StatusBanner(
          kind: StatusKind.success,
          message: S.verificationVerifiedBody,
        ),
      ),
      VerificationStatus.rejected => (
        const StatusBadge(
          label: S.verificationRejected,
          icon: Icons.highlight_off_rounded,
          tone: BadgeTone.danger,
        ),
        const StatusBanner(
          kind: StatusKind.error,
          message: S.verificationRejectedBody,
        ),
      ),
    };

    Widget step(VerificationStep s, String title, String hint) => ChecklistTile(
      title: title,
      subtitle: hint,
      done: v.isDone(s),
      onAction: editable ? () => _completeStep(context, ref, s, title) : null,
    );

    return [
      Wrap(
        spacing: Spacing.sm,
        runSpacing: Spacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            S.verificationStatus,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          badge,
        ],
      ),
      if (note != null) ...[const SizedBox(height: Spacing.sm), note],
      const SizedBox(height: Spacing.md),
      LinkGroup(
        children: [
          step(VerificationStep.selfie, S.stepSelfie, S.stepSelfieBody),
          step(
            VerificationStep.idDocument,
            S.stepIdDocument,
            S.stepIdDocumentBody,
          ),
        ],
      ),
      ApiErrorBanner(error: actions.error),
      if (v.status.isEditable) ...[
        const SizedBox(height: Spacing.lg),
        BhetButton.primary(
          label: S.submitForReview,
          isLoading: busy,
          onPressed: v.canSubmit ? () => _submit(context, ref) : null,
        ),
      ],
    ];
  }
}
