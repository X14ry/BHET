import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_text_field.dart';
import '../../../../core/widgets/entry_page.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/link_tile.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../data/models/safety_models.dart';
import '../../providers/safety_providers.dart';

/// Report user (Figma "Report user"): a reason from the server's list as
/// radio rows on a card, optional details, "also block" (on by default) and
/// a red "Send report". Pops with `true` when the person is now
/// blocked, so the screen behind can close their chat.
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key, required this.target});

  final SafetyTarget? target;

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  final _details = TextEditingController();
  String? _reason;
  bool _alsoBlock = true;
  bool _showRequired = false;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send(SafetyTarget target) async {
    final reason = _reason;
    if (reason == null) {
      setState(() => _showRequired = true);
      return;
    }
    final blocked = await ref
        .read(safetyActionsProvider.notifier)
        .report(
          target,
          reason: reason,
          details: _details.text,
          alsoBlock: _alsoBlock,
        );
    if (blocked == null || !mounted) return;
    showAppSnackBar(context, blocked ? S.reportSentBlocked : S.reportSent);
    context.pop(blocked);
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    if (target == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyView(
          icon: Icons.flag_outlined,
          title: S.report,
          message: S.howToReport,
          actionLabel: S.back,
          onAction: () => context.pop(),
        ),
      );
    }
    final reasons = ref.watch(reportReasonsProvider);
    final state = ref.watch(safetyActionsProvider);
    final theme = Theme.of(context);
    return EntryPage(
      eyebrow: S.safetyEyebrow,
      title: S.reportTitle(target.displayName),
      subtitle: S.reportIntro,
      children: [
        ...reasons.when(
          loading: () => const [
            Padding(
              padding: EdgeInsets.all(Spacing.xl),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (error, _) => [
            ErrorState.from(
              error,
              onRetry: () => ref.invalidate(reportReasonsProvider),
            ),
          ],
          data: (options) => [
            ApiErrorBanner(error: state.error, fieldPaths: const ['details']),
            SectionHeader(
              title: S.reportReason,
              padding: const EdgeInsets.only(bottom: Spacing.sm),
            ),
            if (_showRequired && _reason == null)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.sm),
                child: StatusBanner(
                  kind: StatusKind.error,
                  message: S.reportReasonRequired,
                ),
              ),
            RadioGroup<String>(
              groupValue: _reason,
              onChanged: (value) => setState(() => _reason = value),
              child: LinkGroup(
                children: [
                  for (final r in options)
                    RadioListTile<String>(value: r.code, title: Text(r.label)),
                ],
              ),
            ),
            const SizedBox(height: Spacing.lg),
            BhetTextField(
              controller: _details,
              label: S.reportDetails,
              helperText: S.reportDetailsHelp,
              errorText: serverFieldError(state.error, 'details'),
              maxLength: 1000,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: Spacing.sm),
            LinkGroup(
              children: [
                SwitchListTile(
                  secondary: Icon(
                    Icons.block_rounded,
                    color: theme.colorScheme.error,
                  ),
                  title: const Text(S.alsoBlock),
                  subtitle: const Text(S.blockBody),
                  value: _alsoBlock,
                  onChanged: (value) => setState(() => _alsoBlock = value),
                ),
              ],
            ),
            const SizedBox(height: Spacing.lg),
            BhetButton.danger(
              label: S.sendReport,
              icon: Icons.flag_outlined,
              onPressed: () => _send(target),
              isLoading: state.isLoading,
            ),
          ],
        ),
      ],
    );
  }
}
