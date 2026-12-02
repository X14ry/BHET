import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

/// The look of a [BhetButton].
enum BhetButtonVariant {
  /// Pink, filled: the main action on a screen ("Continue", "Book").
  primary,

  /// Teal, filled: confirmations and money ("Pay", "View booking").
  secondary,

  /// Pink outline on white: the second choice ("Log in", "Not now").
  outline,

  /// Red, filled: destructive or safety actions ("Report", "Delete").
  danger,

  /// Pink text only: low-emphasis links ("Skip", "See all").
  text,
}

/// The one button used across BHET.
///
/// * Full width by default ([expand]), 52 dp tall, 14 dp corners.
/// * While [isLoading] it is disabled, shows a spinner instead of the label,
///   and screen readers hear "<label>, loading".
/// * When [onPressed] is null it is disabled (greyed, not focusable).
/// * The label wraps instead of overflowing at large text sizes.
///
/// Built on the stock Material buttons ([FilledButton], [OutlinedButton],
/// [TextButton]) so focus, ripples and semantics come for free.
class BhetButton extends StatelessWidget {
  const BhetButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = BhetButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  });

  const BhetButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : variant = BhetButtonVariant.primary;

  const BhetButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : variant = BhetButtonVariant.secondary;

  const BhetButton.outline({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : variant = BhetButtonVariant.outline;

  const BhetButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  }) : variant = BhetButtonVariant.danger;

  const BhetButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = false,
  }) : variant = BhetButtonVariant.text;

  final String label;
  final VoidCallback? onPressed;
  final BhetButtonVariant variant;
  final IconData? icon;
  final bool isLoading;

  /// Fills the available width (the design's full-width buttons).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tap = isLoading ? null : onPressed;
    final child = isLoading
        ? const _Spinner()
        : _Label(label: label, icon: icon);

    final Widget button = switch (variant) {
      BhetButtonVariant.primary => FilledButton(onPressed: tap, child: child),
      BhetButtonVariant.secondary => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.secondary,
          foregroundColor: scheme.onSecondary,
        ),
        onPressed: tap,
        child: child,
      ),
      BhetButtonVariant.danger => FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.error,
          foregroundColor: scheme.onError,
        ),
        onPressed: tap,
        child: child,
      ),
      BhetButtonVariant.outline => OutlinedButton(onPressed: tap, child: child),
      BhetButtonVariant.text => TextButton(onPressed: tap, child: child),
    };

    return Semantics(
      button: true,
      label: isLoading ? '$label, ${S.loading}' : null,
      child: expand ? SizedBox(width: double.infinity, child: button) : button,
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, textAlign: TextAlign.center);
    if (icon == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 8),
        Flexible(child: text),
      ],
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: 22,
      child: CircularProgressIndicator(strokeWidth: 2.5),
    );
  }
}
