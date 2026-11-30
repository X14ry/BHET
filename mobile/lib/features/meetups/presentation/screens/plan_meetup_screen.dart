import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/state_views.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../../profile/data/repository/catalog_repository.dart';
import '../../../profile/providers/profile_providers.dart';
import '../../data/models/meetup_models.dart';
import '../../providers/meetups_providers.dart';
import '../widgets/meetup_widgets.dart';

/// Propose a meetup (or a change to [replacesPlanId]) at a seeded public
/// venue. There is no address field: only venues from the list.
class PlanMeetupScreen extends ConsumerStatefulWidget {
  const PlanMeetupScreen({
    super.key,
    required this.connectionId,
    this.replacesPlanId,
    this.now,
  });

  final int connectionId;
  final int? replacesPlanId;

  /// For tests: the current time.
  final DateTime Function()? now;

  static const minLead = Duration(minutes: 15);
  static const maxAhead = Duration(days: 90);

  /// Null when [at] is allowed, else the reason.
  static String? validateTime(DateTime at, DateTime now) {
    if (at.isBefore(now.add(minLead))) return S.timeTooSoon;
    if (at.isAfter(now.add(maxAhead))) return S.timeTooLate;
    return null;
  }

  @override
  ConsumerState<PlanMeetupScreen> createState() => _PlanMeetupScreenState();
}

class _PlanMeetupScreenState extends ConsumerState<PlanMeetupScreen> {
  final _note = TextEditingController();

  /// Until the user picks an area, their own area is used (once loaded).
  int? _areaId;
  bool _areaChosen = false;
  VenueCategory? _category;
  int? _venueId;
  late DateTime _at = _defaultTime();
  bool _submitted = false;

  DateTime _now() => (widget.now ?? DateTime.now)();

  /// Tomorrow at 4 pm: a daytime default the user can change.
  DateTime _defaultTime() {
    final now = _now();
    return DateTime(now.year, now.month, now.day + 1, 16);
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = _now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _at.isBefore(now) ? now : _at,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(PlanMeetupScreen.maxAhead),
    );
    if (picked == null) return;
    setState(
      () => _at = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _at.hour,
        _at.minute,
      ),
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_at),
    );
    if (picked == null) return;
    setState(
      () => _at = DateTime(
        _at.year,
        _at.month,
        _at.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  Future<void> _submit() async {
    setState(() => _submitted = true);
    final venueId = _venueId;
    if (venueId == null || PlanMeetupScreen.validateTime(_at, _now()) != null) {
      return;
    }
    final plan = await ref
        .read(meetupProposerProvider.notifier)
        .propose(
          connectionId: widget.connectionId,
          venueId: venueId,
          scheduledAt: _at,
          note: _note.text,
          replacesPlanId: widget.replacesPlanId,
        );
    if (plan == null || !mounted) return;
    showAppSnackBar(context, S.proposalSent);
    if (widget.replacesPlanId != null) {
      // Back to the old plan's screen, which then shows this one instead.
      context.pop(plan);
    } else {
      context.pushReplacement(AppRoutes.meetup(plan.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(meetupProposerProvider);
    final areas = ref.watch(areasCatalogProvider).value ?? const [];
    final areaId = _areaChosen
        ? _areaId
        : ref.watch(meControllerProvider).value?.area?.id;
    final venues = ref.watch(
      venuesProvider(VenueFilter(areaId: areaId, category: _category)),
    );
    final timeError = _submitted
        ? PlanMeetupScreen.validateTime(_at, _now())
        : null;
    final sortedAreas = [...areas]..sort((a, b) => a.label.compareTo(b.label));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.replacesPlanId == null ? S.planMeetup : S.proposeChange,
        ),
      ),
      body: FormPage(
        children: [
          const StatusBanner(
            kind: StatusKind.info,
            message: S.exactLocationNeverShared,
          ),
          const SizedBox(height: Spacing.md),
          ApiErrorBanner(
            error: state.error,
            fieldPaths: const ['scheduledAt', 'note'],
          ),
          Semantics(
            header: true,
            child: Text(S.chooseVenue, style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: Spacing.sm),
          DropdownButtonFormField<int?>(
            // Rebuilt when the profile's area arrives.
            key: ValueKey('area-$areaId-${sortedAreas.length}'),
            initialValue: sortedAreas.any((a) => a.id == areaId)
                ? areaId
                : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: S.area),
            items: [
              const DropdownMenuItem<int?>(child: Text(S.anyArea)),
              for (final a in sortedAreas)
                DropdownMenuItem<int?>(value: a.id, child: Text(a.label)),
            ],
            onChanged: (value) => setState(() {
              _areaChosen = true;
              _areaId = value;
              _venueId = null;
            }),
          ),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              ChoiceChip(
                label: const Text(S.allCategories),
                selected: _category == null,
                onSelected: (_) => setState(() {
                  _category = null;
                  _venueId = null;
                }),
              ),
              for (final c in VenueCategory.values)
                ChoiceChip(
                  avatar: Icon(venueIcon(c), size: 18),
                  label: Text(c.label),
                  selected: _category == c,
                  onSelected: (_) => setState(() {
                    _category = c;
                    _venueId = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          if (_submitted && _venueId == null)
            Text(
              S.venueRequired,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          venues.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(Spacing.lg),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => ErrorView.from(
              error,
              onRetry: () => ref.invalidate(venuesProvider),
            ),
            data: (list) => list.isEmpty
                ? const EmptyView(
                    icon: Icons.place_outlined,
                    title: S.noVenues,
                    message: S.noVenuesBody,
                  )
                : RadioGroup<int>(
                    groupValue: _venueId,
                    onChanged: (value) => setState(() => _venueId = value),
                    child: Column(
                      children: [
                        for (final v in list)
                          RadioListTile<int>(
                            contentPadding: EdgeInsets.zero,
                            value: v.id,
                            secondary: Icon(venueIcon(v.category)),
                            title: Text(v.name),
                            subtitle: Text(
                              [
                                '${v.area.label} · ${v.category.label}',
                                if (v.publicNote != null) v.publicNote!,
                              ].join('\n'),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: Spacing.md),
          Semantics(
            header: true,
            child: Text(S.when, style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                  '${S.date}: ${DateFormat.MMMEd().format(_at)}',
                  semanticsLabel:
                      '${S.chooseDate}. ${DateFormat.yMMMMEEEEd().format(_at)}',
                ),
              ),
              OutlinedButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule),
                label: Text(
                  '${S.time}: ${DateFormat.jm().format(_at)}',
                  semanticsLabel:
                      '${S.chooseTime}. ${DateFormat.jm().format(_at)}',
                ),
              ),
            ],
          ),
          if (timeError != null)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.xs),
              child: Text(
                timeError,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          const SizedBox(height: Spacing.md),
          TextField(
            controller: _note,
            maxLength: 300,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: S.meetupNote,
              helperText: S.meetupNoteHelp,
              helperMaxLines: 3,
              errorText: serverFieldError(state.error, 'note'),
            ),
          ),
          const SizedBox(height: Spacing.lg),
          PrimaryButton(
            label: widget.replacesPlanId == null
                ? S.sendProposal
                : S.proposeChange,
            onPressed: _submit,
            isLoading: state.isLoading,
          ),
        ],
      ),
    );
  }
}
