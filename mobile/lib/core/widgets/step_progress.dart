import 'package:flutter/material.dart';

import '../theme/spacing.dart';

/// "Step 2 of 4" with a segmented bar, for multi-step forms (sign-up and
/// profile setup). Read as one phrase by screen readers.
class StepProgress extends StatelessWidget {
  const StepProgress({
    super.key,
    required this.current,
    required this.total,
    this.label,
  }) : assert(current >= 1 && current <= total);

  /// 1-based.
  final int current;
  final int total;

  /// What this step is about, e.g. "About you".
  final String? label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final caption = 'Step $current of $total';
    return Semantics(
      label: label == null ? caption : '$caption: $label',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              for (var i = 1; i <= total; i++) ...[
                if (i > 1) const SizedBox(width: Spacing.xs + 2),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    height: 6,
                    decoration: BoxDecoration(
                      color: i <= current
                          ? scheme.primary
                          : scheme.outlineVariant,
                      borderRadius: Radii.pillAll,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: Spacing.sm),
          Text(
            label == null ? caption : '$caption · $label',
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Named steps in a row, such as the booking flow
/// "Activity → Time → Place → Pay".
///
/// Done steps show a teal check, the current step a pink number, later
/// steps a grey outlined number, so the state is shown by shape and text,
/// not only colour. With [onStepTapped], finished steps can be revisited.
class StepTabs extends StatelessWidget {
  const StepTabs({
    super.key,
    required this.steps,
    required this.current,
    this.onStepTapped,
  }) : assert(current >= 0 && current < steps.length);

  final List<String> steps;

  /// 0-based index of the current step.
  final int current;

  /// Called with the index of a finished step the user tapped.
  final ValueChanged<int>? onStepTapped;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++)
          Expanded(
            child: _StepTab(
              index: i,
              count: steps.length,
              label: steps[i],
              state: i < current
                  ? _StepState.done
                  : i == current
                  ? _StepState.current
                  : _StepState.upcoming,
              onTap: i < current && onStepTapped != null
                  ? () => onStepTapped!(i)
                  : null,
            ),
          ),
      ],
    );
  }
}

enum _StepState { done, current, upcoming }

class _StepTab extends StatelessWidget {
  const _StepTab({
    required this.index,
    required this.count,
    required this.label,
    required this.state,
    this.onTap,
  });

  final int index;
  final int count;
  final String label;
  final _StepState state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (fill, foreground, border) = switch (state) {
      _StepState.done => (
        scheme.secondary,
        scheme.onSecondary,
        scheme.secondary,
      ),
      _StepState.current => (scheme.primary, scheme.onPrimary, scheme.primary),
      _StepState.upcoming => (
        Colors.transparent,
        scheme.onSurfaceVariant,
        scheme.outlineVariant,
      ),
    };
    final status = switch (state) {
      _StepState.done => 'done',
      _StepState.current => 'current step',
      _StepState.upcoming => 'not started',
    };
    return Semantics(
      label: 'Step ${index + 1} of $count, $label, $status',
      button: onTap != null,
      selected: state == _StepState.current,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.inputAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Spacing.minTouchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: fill,
                    shape: BoxShape.circle,
                    border: Border.all(color: border, width: 1.5),
                  ),
                  child: state == _StepState.done
                      ? Icon(Icons.check_rounded, size: 18, color: foreground)
                      : Text(
                          '${index + 1}',
                          textScaler: TextScaler.noScaling,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: foreground,
                          ),
                        ),
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: state == _StepState.upcoming
                        ? scheme.onSurfaceVariant
                        : scheme.onSurface,
                    fontWeight: state == _StepState.current
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
