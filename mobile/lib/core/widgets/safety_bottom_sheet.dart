import 'package:flutter/material.dart';

import '../theme/spacing.dart';

/// One action in a [SafetyBottomSheet].
class SafetySheetOption<T> {
  const SafetySheetOption({
    required this.value,
    required this.icon,
    required this.title,
    this.subtitle,
    this.danger = false,
  });

  /// Returned by [showSafetyBottomSheet] when picked.
  final T value;
  final IconData icon;
  final String title;
  final String? subtitle;

  /// Red icon and title (Block, Report).
  final bool danger;
}

/// The sheet behind every shield button: a teal shield header, a title
/// ("Safety with Maya"), an optional reassurance line, then the actions.
/// Danger actions are red on a red-tinted circle; their own icon and title
/// (Block, Report) say what they do, so colour is never the only cue.
/// Presentational only: the caller decides what each value does.
class SafetyBottomSheet<T> extends StatelessWidget {
  const SafetyBottomSheet({
    super.key,
    required this.title,
    required this.options,
    this.message,
  });

  final String title;
  final String? message;
  final List<SafetySheetOption<T>> options;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Spacing.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.shield_outlined,
                        color: scheme.secondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: Spacing.sm + 4),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (message != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.lg,
                  Spacing.sm,
                  Spacing.lg,
                  0,
                ),
                child: Text(
                  message!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: Spacing.sm),
            for (final option in options) _OptionTile(option: option),
          ],
        ),
      ),
    );
  }
}

class _OptionTile<T> extends StatelessWidget {
  const _OptionTile({required this.option});

  final SafetySheetOption<T> option;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = option.danger ? scheme.error : scheme.onSurface;
    final tint = option.danger
        ? scheme.errorContainer
        : scheme.surfaceContainerHigh;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
        child: Icon(option.icon, color: color, size: 22),
      ),
      title: Text(option.title, style: TextStyle(color: color)),
      subtitle: option.subtitle == null ? null : Text(option.subtitle!),
      onTap: () => Navigator.pop(context, option.value),
    );
  }
}

/// Opens a [SafetyBottomSheet] and returns the picked option's value, or
/// null when it was dismissed.
Future<T?> showSafetyBottomSheet<T>(
  BuildContext context, {
  required String title,
  required List<SafetySheetOption<T>> options,
  String? message,
}) {
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) =>
        SafetyBottomSheet<T>(title: title, message: message, options: options),
  );
}
