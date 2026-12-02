import 'package:flutter/material.dart';

import '../theme/spacing.dart';

/// [TipCard] colours: soft pink for advice, soft red for urgent help.
enum TipTone { brand, danger }

/// A soft pink card with a small label and a line of advice, such as the
/// safety tip at the top of a chat (Figma "Chat with Maya"). An optional
/// link opens more ("Safety tips"). [TipTone.danger] makes it soft red, for
/// urgent help (Figma "Safety center").
///
/// The label is spelled out (not only the pink colour), and the whole tip
/// reads as one item: "Safety tip: Meet in a public place.".
class TipCard extends StatelessWidget {
  const TipCard({
    super.key,
    required this.label,
    required this.message,
    this.icon = Icons.shield_outlined,
    this.actionLabel,
    this.onAction,
    this.tone = TipTone.brand,
    this.child,
  });

  final String label;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final TipTone tone;

  /// Extra content under the message, such as buttons.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final danger = tone == TipTone.danger;
    final ink = danger ? scheme.onErrorContainer : scheme.onPrimaryContainer;
    final iconColor = danger ? scheme.error : scheme.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.sm + 4,
        Spacing.md,
        Spacing.sm + 4,
      ),
      decoration: BoxDecoration(
        color: danger ? scheme.errorContainer : scheme.primaryContainer,
        borderRadius: Radii.cardAll,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Icon(icon, size: 20, color: iconColor)),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Advice: a small capitalised tag. Urgent help: a
                      // heading in its own words ("Need help right now?").
                      if (danger)
                        Text(
                          label,
                          semanticsLabel: '$label:',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: scheme.error,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      else
                        Text(
                          label.toUpperCase(),
                          semanticsLabel: '$label:',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: ink,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      SizedBox(height: danger ? Spacing.xs : 2),
                      Text(
                        message,
                        style: theme.textTheme.bodyMedium?.copyWith(color: ink),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (child != null) ...[const SizedBox(height: Spacing.sm), child!],
          if (actionLabel != null && onAction != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(foregroundColor: ink),
                child: Text(actionLabel!),
              ),
            ),
        ],
      ),
    );
  }
}
