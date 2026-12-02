import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/safety_bottom_sheet.dart';
import '../../data/models/safety_models.dart';
import '../../providers/safety_providers.dart';

enum _SafetyOption { hide, unmatch, block, report, tips }

/// The shield button: on every profile card, the full profile and the chat
/// app bar. One tap opens the [SafetyBottomSheet]; a second tap picks the
/// action.
class SafetyShieldButton extends StatelessWidget {
  const SafetyShieldButton({
    super.key,
    required this.target,
    this.onHide,
    this.afterEnded,
    this.onImage = false,
  });

  final SafetyTarget target;
  final Future<void> Function()? onHide;
  final VoidCallback? afterEnded;

  /// Drawn over a photo: a filled button so it stays visible on any image.
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    void open() => showSafetySheet(
      context,
      target: target,
      onHide: onHide,
      afterEnded: afterEnded,
    );
    const icon = Icon(Icons.shield_outlined);
    final tooltip = S.safetyFor(target.displayName);
    return onImage
        ? IconButton.filledTonal(tooltip: tooltip, icon: icon, onPressed: open)
        : IconButton(tooltip: tooltip, icon: icon, onPressed: open);
  }
}

/// Hide (only where [onHide] is given: discovery), Unmatch (only with a
/// connection), Block, Report and Safety tips. Unmatch and block ask first.
/// [afterEnded] runs once the person is gone (unmatched, blocked, or
/// reported and blocked), for example to leave their chat.
Future<void> showSafetySheet(
  BuildContext context, {
  required SafetyTarget target,
  Future<void> Function()? onHide,
  VoidCallback? afterEnded,
}) async {
  final choice = await showSafetyBottomSheet<_SafetyOption>(
    context,
    title: S.safetyFor(target.displayName),
    message: S.safetySheetMessage,
    options: [
      if (onHide != null)
        const SafetySheetOption(
          value: _SafetyOption.hide,
          icon: Icons.visibility_off_outlined,
          title: S.hideOption,
          subtitle: S.hideOptionBody,
        ),
      if (target.connectionId != null)
        const SafetySheetOption(
          value: _SafetyOption.unmatch,
          icon: Icons.person_remove_outlined,
          title: S.unmatch,
          subtitle: S.unmatchBody,
        ),
      const SafetySheetOption(
        value: _SafetyOption.block,
        icon: Icons.block_rounded,
        title: S.block,
        subtitle: S.blockBody,
        danger: true,
      ),
      const SafetySheetOption(
        value: _SafetyOption.report,
        icon: Icons.flag_outlined,
        title: S.report,
        subtitle: S.reportBody,
        danger: true,
      ),
      const SafetySheetOption(
        value: _SafetyOption.tips,
        icon: Icons.health_and_safety_outlined,
        title: S.safetyTips,
        subtitle: S.safetyTipsBody,
      ),
    ],
  );
  if (choice == null || !context.mounted) return;

  // Captured now: the screen behind may close when the person is gone.
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context);
  void notify(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<bool?> withActions(
    Future<bool?> Function(SafetyActions actions) action,
  ) async {
    // Keeps the auto-disposed notifier alive for the whole request.
    final subscription = container.listen(safetyActionsProvider, (_, _) {});
    try {
      final actions = container.read(safetyActionsProvider.notifier);
      final result = await action(actions);
      if (result == null) notify(actions.error?.message ?? S.unknownError);
      return result;
    } finally {
      subscription.close();
    }
  }

  switch (choice) {
    case _SafetyOption.hide:
      await onHide!();
    case _SafetyOption.unmatch:
      if (!await _confirm(
        context,
        S.unmatchQuestion(target.displayName),
        S.unmatchConfirmBody,
        S.unmatch,
      )) {
        return;
      }
      if (await withActions((a) => a.unmatch(target)) == true) {
        notify(S.unmatched(target.displayName));
        afterEnded?.call();
      }
    case _SafetyOption.block:
      if (!await _confirm(
        context,
        S.blockQuestion(target.displayName),
        S.blockConfirmBody,
        S.block,
      )) {
        return;
      }
      if (await withActions((a) => a.block(target)) == true) {
        notify(S.blocked(target.displayName));
        afterEnded?.call();
      }
    case _SafetyOption.report:
      final blocked = await router.push<bool>(AppRoutes.report, extra: target);
      if (blocked == true) afterEnded?.call();
    case _SafetyOption.tips:
      await router.push(AppRoutes.safetyCenter);
  }
}

Future<bool> _confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async {
  if (!context.mounted) return false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text(S.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return confirmed == true;
}
