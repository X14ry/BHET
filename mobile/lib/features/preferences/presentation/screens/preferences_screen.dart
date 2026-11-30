import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../../profile/data/models/profile_models.dart';
import '../../../profile/data/repository/catalog_repository.dart';
import '../../data/models/preferences.dart';
import '../../providers/preferences_providers.dart';

/// Who to see in discovery. In [setup] mode it is the last setup step and
/// leads to discovery; otherwise it saves and goes back.
class PreferencesScreen extends ConsumerWidget {
  const PreferencesScreen({super.key, this.setup = false});

  final bool setup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final genders = ref.watch(gendersCatalogProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text(S.preferencesTitle),
        automaticallyImplyLeading: !setup,
      ),
      body: switch ((prefs, genders)) {
        (AsyncError(:final error), _) ||
        (_, AsyncError(:final error)) => ErrorView.from(
          error,
          onRetry: () {
            ref.invalidate(preferencesProvider);
            ref.invalidate(gendersCatalogProvider);
          },
        ),
        (AsyncData(value: final p), AsyncData(value: final g)) =>
          _PreferencesForm(initial: p, genders: g, setup: setup),
        _ => const LoadingView(),
      },
    );
  }
}

class _PreferencesForm extends ConsumerStatefulWidget {
  const _PreferencesForm({
    required this.initial,
    required this.genders,
    required this.setup,
  });

  final DiscoveryPreferences initial;
  final List<GenderOption> genders;
  final bool setup;

  @override
  ConsumerState<_PreferencesForm> createState() => _PreferencesFormState();
}

class _PreferencesFormState extends ConsumerState<_PreferencesForm> {
  late DiscoveryPreferences _prefs = widget.initial;

  Future<void> _save() async {
    final saved = await ref
        .read(preferencesSaverProvider.notifier)
        .save(_prefs);
    if (saved == null || !mounted) return;
    if (widget.setup) {
      context.go(AppRoutes.discover);
    } else {
      showAppSnackBar(context, S.saved);
      context.pop();
    }
  }

  void _toggleGender(String code, bool on) {
    final current = {...?_prefs.showGender};
    on ? current.add(code) : current.remove(code);
    setState(
      () => _prefs = _prefs.copyWith(
        showGender: () => current.isEmpty ? null : current.toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(preferencesSaverProvider);
    final everyone = _prefs.showGender == null;
    return FormPage(
      children: [
        if (widget.setup) ...[
          const Text(S.preferencesSetupBody),
          const SizedBox(height: Spacing.lg),
        ],
        ApiErrorBanner(error: state.error),
        Semantics(
          header: true,
          child: Text(S.showMe, style: theme.textTheme.titleMedium),
        ),
        const SizedBox(height: Spacing.sm),
        SegmentedButton<IntentionFilter>(
          segments: [
            for (final f in IntentionFilter.values)
              ButtonSegment(value: f, label: Text(f.label)),
          ],
          selected: {_prefs.intentionFilter},
          onSelectionChanged: (s) => setState(
            () => _prefs = _prefs.copyWith(intentionFilter: s.first),
          ),
        ),
        const SizedBox(height: Spacing.lg),
        Semantics(
          header: true,
          child: Text(S.ageRange, style: theme.textTheme.titleMedium),
        ),
        Text(S.ageRangeValue(_prefs.ageMin, _prefs.ageMax)),
        RangeSlider(
          min: DiscoveryPreferences.ageLimitMin.toDouble(),
          max: DiscoveryPreferences.ageLimitMax.toDouble(),
          divisions:
              DiscoveryPreferences.ageLimitMax -
              DiscoveryPreferences.ageLimitMin,
          values: RangeValues(
            _prefs.ageMin.toDouble(),
            _prefs.ageMax.toDouble(),
          ),
          labels: RangeLabels('${_prefs.ageMin}', '${_prefs.ageMax}'),
          semanticFormatterCallback: (value) => '${value.round()} years',
          onChanged: (range) => setState(
            () => _prefs = _prefs.copyWith(
              ageMin: range.start.round(),
              ageMax: range.end.round(),
            ),
          ),
        ),
        const SizedBox(height: Spacing.md),
        Semantics(
          header: true,
          child: Text(S.distance, style: theme.textTheme.titleMedium),
        ),
        const Text(S.distanceHelp),
        const SizedBox(height: Spacing.sm),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            for (final km in DiscoveryPreferences.distanceBands)
              ChoiceChip(
                label: Text(distanceLabel(km)),
                selected: _prefs.maxDistanceKm == km,
                onSelected: (_) => setState(
                  () => _prefs = _prefs.copyWith(maxDistanceKm: () => km),
                ),
              ),
          ],
        ),
        const SizedBox(height: Spacing.lg),
        Semantics(
          header: true,
          child: Text(S.genders, style: theme.textTheme.titleMedium),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(S.everyone),
          value: everyone,
          onChanged: (on) => setState(
            () => _prefs = _prefs.copyWith(
              showGender: () =>
                  on ? null : [for (final g in widget.genders) g.code],
            ),
          ),
        ),
        if (!everyone)
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              for (final g in widget.genders)
                FilterChip(
                  label: Text(g.label),
                  selected: _prefs.showGender!.contains(g.code),
                  onSelected: (on) => _toggleGender(g.code, on),
                ),
            ],
          ),
        const SizedBox(height: Spacing.xl),
        PrimaryButton(
          label: widget.setup ? S.startDiscovering : S.save,
          onPressed: _save,
          isLoading: state.isLoading,
        ),
      ],
    );
  }
}
