import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/spacing.dart';

/// One step of a checklist (Figma "Identity verification"): a pink check
/// when done or an empty circle when not, the step's title and hint, and on
/// the right either "Done" or a button to start it.
///
/// Done or not is said in words too ("Done" on the right, and "Done" / "To
/// do" for screen readers), never only by the icon or its colour.
class ChecklistTile extends StatelessWidget {
  const ChecklistTile({
    super.key,
    required this.title,
    required this.done,
    this.subtitle,
    this.actionLabel = S.stepStart,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final bool done;
  final String actionLabel;

  /// Null hides the button (for example while the step is locked).
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm + 2,
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              done
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: done ? scheme.primary : scheme.onSurfaceVariant,
              size: 28,
            ),
          ),
          const SizedBox(width: Spacing.sm + 4),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  Text(
                    subtitle ?? (done ? S.stepDone : S.stepToDo),
                    semanticsLabel: [
                      done ? S.stepDone : S.stepToDo,
                      ?subtitle,
                    ].join('. '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: Spacing.sm),
          if (done)
            ExcludeSemantics(
              child: Text(
                S.stepDone,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else if (onAction != null)
            TextButton(
              onPressed: onAction,
              child: Text(actionLabel, semanticsLabel: '$actionLabel: $title'),
            ),
        ],
      ),
    );
  }
}
