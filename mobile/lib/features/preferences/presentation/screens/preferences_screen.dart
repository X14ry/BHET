import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/bhet_chip.dart';
import '../../../../core/widgets/entry_page.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../../profile/data/models/profile_models.dart';
import '../../../profile/data/repository/catalog_repository.dart';
import '../../data/models/preferences.dart';
import '../../providers/preferences_providers.dart';

/// "Match filters" (Figma): age and distance sliders, who they are looking
/// for, and which genders to show. In [setup] mode it is the last setup
/// step and leads to "You're ready"; otherwise it saves and goes back to
/// Discover, which reloads its cards.
class PreferencesScreen extends ConsumerWidget {
  const PreferencesScreen({super.key, this.setup = false});

  final bool setup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final genders = ref.watch(gendersCatalogProvider);
    Widget plain(Widget body) => Scaffold(
      appBar: AppBar(automaticallyImplyLeading: !setup),
      body: body,
    );
    return switch ((prefs, genders)) {
      (AsyncError(:final error), _) || (_, AsyncError(:final error)) => plain(
        ErrorView.from(
          error,
          onRetry: () {
            ref.invalidate(preferencesProvider);
            ref.invalidate(gendersCatalogProvider);
          },
        ),
      ),
      (AsyncData(value: final p), AsyncData(value: final g)) => EntryPage(
        showBack: !setup,
        eyebrow: S.filtersEyebrow,
        title: S.preferencesTitle,
        subtitle: setup ? S.preferencesSetupBody : S.filtersSubtitle,
        children: [_FiltersForm(initial: p, genders: g, setup: setup)],
      ),
      _ => plain(const LoadingView()),
    };
  }
}

class _FiltersForm extends ConsumerStatefulWidget {
  const _FiltersForm({
    required this.initial,
    required this.genders,
    required this.setup,
  });

  final DiscoveryPreferences initial;
  final List<GenderOption> genders;
  final bool setup;

  @override
  ConsumerState<_FiltersForm> createState() => _FiltersFormState();
}

class _FiltersFormState extends ConsumerState<_FiltersForm> {
  late DiscoveryPreferences _prefs = widget.initial;

  static const _bands = DiscoveryPreferences.distanceBands;

  Future<void> _save() async {
    final saved = await ref
        .read(preferencesSaverProvider.notifier)
        .save(_prefs);
    if (saved == null || !mounted) return;
    if (widget.setup) {
      context.go(AppRoutes.ready);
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
    final state = ref.watch(preferencesSaverProvider);
    final everyone = _prefs.showGender == null;
    final bandIndex = _bands
        .indexOf(_prefs.maxDistanceKm)
        .clamp(0, _bands.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ApiErrorBanner(error: state.error),
        BhetCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _LabelValue(
                label: S.ageLabel,
                value: S.ageRangeShort(_prefs.ageMin, _prefs.ageMax),
              ),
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
              const SizedBox(height: Spacing.sm),
              _LabelValue(
                label: S.distance,
                value: distanceLabel(_prefs.maxDistanceKm),
              ),
              Slider(
                key: const ValueKey('distance-slider'),
                min: 0,
                max: (_bands.length - 1).toDouble(),
                divisions: _bands.length - 1,
                value: bandIndex.toDouble(),
                label: distanceLabel(_prefs.maxDistanceKm),
                semanticFormatterCallback: (value) =>
                    distanceLabel(_bands[value.round()]),
                onChanged: (value) => setState(
                  () => _prefs = _prefs.copyWith(
                    maxDistanceKm: () => _bands[value.round()],
                  ),
                ),
              ),
              Text(
                S.distanceHelp,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.lg),
        const _Heading(S.lookingFor),
        const SizedBox(height: Spacing.sm),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            for (final f in IntentionFilter.values)
              BhetChip(
                label: f.label,
                selected: _prefs.intentionFilter == f,
                onSelected: (_) => setState(
                  () => _prefs = _prefs.copyWith(intentionFilter: f),
                ),
              ),
          ],
        ),
        const SizedBox(height: Spacing.lg),
        const _Heading(S.genders),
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
                BhetChip(
                  label: g.label,
                  selected: _prefs.showGender!.contains(g.code),
                  onSelected: (on) => _toggleGender(g.code, on),
                ),
            ],
          ),
        const SizedBox(height: Spacing.xl),
        PrimaryButton(
          label: widget.setup ? S.continueLabel : S.applyFilters,
          onPressed: _save,
          isLoading: state.isLoading,
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// "Age ........ 22–34": the setting's name and its current value.
class _LabelValue extends StatelessWidget {
  const _LabelValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Spacing.sm,
        children: [
          Text(
            label,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
