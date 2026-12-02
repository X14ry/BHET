import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/models/intention.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/bhet_chip.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../../auth/providers/auth_forms.dart';
import '../../data/models/profile_models.dart';
import '../../data/repository/catalog_repository.dart';
import '../../providers/profile_providers.dart';
import 'photo_grid.dart';

/// Called after a step was saved on the server.
typedef StepSaved = void Function(MyProfile me);

/// Step 1: display name, gender, bio.
class BasicsStep extends ConsumerStatefulWidget {
  const BasicsStep({
    super.key,
    required this.me,
    required this.onSaved,
    required this.actionLabel,
  });

  final MyProfile me;
  final StepSaved onSaved;
  final String actionLabel;

  @override
  ConsumerState<BasicsStep> createState() => _BasicsStepState();
}

class _BasicsStepState extends ConsumerState<BasicsStep> {
  final _formKey = GlobalKey<FormState>();
  // A new profile starts with the name typed on "Create your account".
  late final _name = TextEditingController(
    text: (widget.me.displayName ?? '').isEmpty
        ? ref.read(signupNameProvider)
        : widget.me.displayName,
  );
  late final _bio = TextEditingController(text: widget.me.bio);
  late String? _gender = widget.me.gender;

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final me = await ref
        .read(profileSaverProvider.notifier)
        .saveBasics(
          displayName: _name.text.trim(),
          gender: _gender!,
          bio: _bio.text,
        );
    if (me != null && mounted) widget.onSaved(me);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileSaverProvider);
    final genders = ref.watch(gendersCatalogProvider);
    return genders.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView.from(
        error,
        onRetry: () => ref.invalidate(gendersCatalogProvider),
      ),
      data: (options) => Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ApiErrorBanner(
              error: state.error,
              fieldPaths: const ['displayName', 'gender', 'bio'],
            ),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              maxLength: 50,
              validator: Validators.displayName,
              decoration: InputDecoration(
                labelText: S.displayName,
                helperText: S.displayNameHelp,
                errorText: serverFieldError(state.error, 'displayName'),
              ),
            ),
            const SizedBox(height: Spacing.md),
            DropdownButtonFormField<String>(
              initialValue: options.any((o) => o.code == _gender)
                  ? _gender
                  : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: S.gender),
              validator: (value) => value == null ? S.genderRequired : null,
              items: [
                for (final o in options)
                  DropdownMenuItem(value: o.code, child: Text(o.label)),
              ],
              onChanged: (value) => setState(() => _gender = value),
            ),
            const SizedBox(height: Spacing.md),
            TextFormField(
              controller: _bio,
              maxLength: 300,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: S.bio,
                helperText: S.bioHelp,
                alignLabelWithHint: true,
                errorText: serverFieldError(state.error, 'bio'),
              ),
            ),
            const SizedBox(height: Spacing.lg),
            PrimaryButton(
              label: widget.actionLabel,
              onPressed: _save,
              isLoading: state.isLoading,
            ),
          ],
        ),
      ),
    );
  }
}

/// Step 2: Friends or Dating.
class IntentionStep extends ConsumerStatefulWidget {
  const IntentionStep({
    super.key,
    required this.me,
    required this.onSaved,
    required this.actionLabel,
  });

  final MyProfile me;
  final StepSaved onSaved;
  final String actionLabel;

  @override
  ConsumerState<IntentionStep> createState() => _IntentionStepState();
}

class _IntentionStepState extends ConsumerState<IntentionStep> {
  late Intention? _choice = widget.me.intention;
  bool _showRequired = false;

  Future<void> _save() async {
    final choice = _choice;
    if (choice == null) {
      setState(() => _showRequired = true);
      return;
    }
    final me = await ref
        .read(profileSaverProvider.notifier)
        .saveIntention(choice);
    if (me != null && mounted) widget.onSaved(me);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileSaverProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(S.intentionHelp),
        const SizedBox(height: Spacing.md),
        ApiErrorBanner(error: state.error),
        for (final intention in Intention.values) ...[
          _IntentionOption(
            intention: intention,
            selected: _choice == intention,
            onTap: () => setState(() {
              _choice = intention;
              _showRequired = false;
            }),
          ),
          const SizedBox(height: Spacing.md),
        ],
        if (_showRequired)
          Text(
            S.chooseIntention,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        const SizedBox(height: Spacing.md),
        PrimaryButton(
          label: widget.actionLabel,
          onPressed: _save,
          isLoading: state.isLoading,
        ),
      ],
    );
  }
}

class _IntentionOption extends StatelessWidget {
  const _IntentionOption({
    required this.intention,
    required this.selected,
    required this.onTap,
  });

  final Intention intention;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final (icon, color, description) = switch (intention) {
      Intention.friends => (
        Icons.diversity_3,
        dark ? AppColors.friendsDark : AppColors.friends,
        S.friendsDescription,
      ),
      Intention.dating => (
        Icons.favorite,
        dark ? AppColors.datingDark : AppColors.dating,
        S.datingDescription,
      ),
    };
    final scheme = theme.colorScheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: '${intention.label}. $description',
      excludeSemantics: true,
      child: Material(
        color: selected
            ? color.withValues(alpha: 0.08)
            : scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.cardAll,
          side: BorderSide(
            color: selected ? color : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Spacing.md),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 28),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(intention.label, style: theme.textTheme.titleMedium),
                      Text(description),
                    ],
                  ),
                ),
                // Selection is shown by the icon too, not only by colour.
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: selected ? color : scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Step 3: 3-10 interests from the catalog.
class InterestsStep extends ConsumerStatefulWidget {
  const InterestsStep({
    super.key,
    required this.me,
    required this.onSaved,
    required this.actionLabel,
  });

  final MyProfile me;
  final StepSaved onSaved;
  final String actionLabel;

  @override
  ConsumerState<InterestsStep> createState() => _InterestsStepState();
}

class _InterestsStepState extends ConsumerState<InterestsStep> {
  late final Set<int> _selected = {
    for (final interest in widget.me.interests) interest.id,
  };
  bool _showRange = false;

  bool get _valid => _selected.length >= 3 && _selected.length <= 10;

  Future<void> _save() async {
    if (!_valid) {
      setState(() => _showRange = true);
      return;
    }
    final me = await ref
        .read(profileSaverProvider.notifier)
        .saveInterests(_selected.toList());
    if (me != null && mounted) widget.onSaved(me);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileSaverProvider);
    final catalog = ref.watch(interestsCatalogProvider);
    final theme = Theme.of(context);
    return catalog.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView.from(
        error,
        onRetry: () => ref.invalidate(interestsCatalogProvider),
      ),
      data: (interests) {
        final byCategory = <String, List<Interest>>{};
        for (final interest in interests) {
          byCategory
              .putIfAbsent(interest.category ?? 'Other', () => [])
              .add(interest);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                S.interestsSelected(_selected.length),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: _showRange && !_valid ? theme.colorScheme.error : null,
                ),
              ),
            ),
            if (_showRange && !_valid)
              Text(
                S.interestsRange,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            const SizedBox(height: Spacing.md),
            ApiErrorBanner(error: state.error),
            for (final entry in byCategory.entries) ...[
              Semantics(
                header: true,
                child: Text(
                  entry.key,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: Spacing.sm),
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  for (final interest in entry.value)
                    BhetChip(
                      label: interest.name,
                      selected: _selected.contains(interest.id),
                      onSelected: (on) => setState(() {
                        if (on && _selected.length >= 10) return;
                        on
                            ? _selected.add(interest.id)
                            : _selected.remove(interest.id);
                      }),
                    ),
                ],
              ),
              const SizedBox(height: Spacing.md),
            ],
            PrimaryButton(
              label: widget.actionLabel,
              onPressed: _save,
              isLoading: state.isLoading,
            ),
          ],
        );
      },
    );
  }
}

/// Step 4: area (+ visibility) and optional photos.
class PhotosAreaStep extends ConsumerStatefulWidget {
  const PhotosAreaStep({
    super.key,
    required this.me,
    required this.onSaved,
    required this.actionLabel,
  });

  final MyProfile me;
  final StepSaved onSaved;
  final String actionLabel;

  @override
  ConsumerState<PhotosAreaStep> createState() => _PhotosAreaStepState();
}

class _PhotosAreaStepState extends ConsumerState<PhotosAreaStep> {
  final _formKey = GlobalKey<FormState>();
  late int? _areaId = widget.me.area?.id;
  late bool _showArea = widget.me.showArea;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final me = await ref
        .read(profileSaverProvider.notifier)
        .saveArea(areaId: _areaId!, showArea: _showArea);
    if (me != null && mounted) widget.onSaved(me);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileSaverProvider);
    final areas = ref.watch(areasCatalogProvider);
    final photos =
        ref.watch(meControllerProvider).value?.photos ?? widget.me.photos;
    return areas.when(
      loading: () => const LoadingView(),
      error: (error, _) => ErrorView.from(
        error,
        onRetry: () => ref.invalidate(areasCatalogProvider),
      ),
      data: (options) {
        final sorted = [...options]..sort((a, b) => a.label.compareTo(b.label));
        return Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ApiErrorBanner(error: state.error, fieldPaths: const ['areaId']),
              DropdownButtonFormField<int>(
                initialValue: sorted.any((a) => a.id == _areaId)
                    ? _areaId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: S.area,
                  helperText: S.areaHelp,
                ),
                validator: (value) => value == null ? S.areaRequired : null,
                items: [
                  for (final a in sorted)
                    DropdownMenuItem(value: a.id, child: Text(a.label)),
                ],
                onChanged: (value) => setState(() => _areaId = value),
              ),
              const SizedBox(height: Spacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(S.showArea),
                subtitle: const Text(S.showAreaHelp),
                value: _showArea,
                onChanged: (value) => setState(() => _showArea = value),
              ),
              const SizedBox(height: Spacing.md),
              Text(S.photos, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: Spacing.xs),
              const Text(S.photosHelp),
              const SizedBox(height: Spacing.sm),
              PhotoGrid(photos: photos),
              const SizedBox(height: Spacing.lg),
              PrimaryButton(
                label: widget.actionLabel,
                onPressed: _save,
                isLoading: state.isLoading,
              ),
            ],
          ),
        );
      },
    );
  }
}
