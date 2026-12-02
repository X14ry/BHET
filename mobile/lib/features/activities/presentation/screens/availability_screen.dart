import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/bhet_chip.dart';
import '../../../../core/widgets/entry_page.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../data/models/activity_models.dart';
import '../../providers/activities_providers.dart';
import '../widgets/activity_widgets.dart';

/// "When I'm free" (Figma "Availability"): pick days on the calendar, then
/// morning / afternoon / evening for each. Days with free time get a dot.
/// Activities that fit are marked "Fits my time".
class AvailabilityScreen extends ConsumerWidget {
  const AvailabilityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slots = ref.watch(availabilityProvider);
    return slots.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState.from(
          error,
          onRetry: () => ref.invalidate(availabilityProvider),
        ),
      ),
      data: (initial) => _AvailabilityEditor(initial: initial),
    );
  }
}

String _key(DateTime day) => DateFormat('yyyy-MM-dd').format(day);

class _AvailabilityEditor extends ConsumerStatefulWidget {
  const _AvailabilityEditor({required this.initial});

  final Map<String, Set<DayPart>> initial;

  @override
  ConsumerState<_AvailabilityEditor> createState() =>
      _AvailabilityEditorState();
}

class _AvailabilityEditorState extends ConsumerState<_AvailabilityEditor> {
  late final Map<String, Set<DayPart>> _slots = {
    for (final e in widget.initial.entries) e.key: {...e.value},
  };
  late DateTime _day = DateUtils.dateOnly(DateTime.now());

  void _toggle(DayPart part, bool on) {
    setState(() {
      final parts = _slots.putIfAbsent(_key(_day), () => <DayPart>{});
      on ? parts.add(part) : parts.remove(part);
      if (parts.isEmpty) _slots.remove(_key(_day));
    });
  }

  Future<void> _save() async {
    final saved = await ref
        .read(bookingActionsProvider.notifier)
        .saveAvailability(_slots);
    if (saved != null && mounted) showAppSnackBar(context, S.availabilitySaved);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final actions = ref.watch(bookingActionsProvider);
    final today = DateUtils.dateOnly(DateTime.now());
    final parts = _slots[_key(_day)] ?? const <DayPart>{};
    return EntryPage(
      eyebrow: S.availabilityEyebrow,
      title: S.whenImFree,
      subtitle: S.availabilityIntro,
      children: [
        BhetCard(
          padding: const EdgeInsets.all(Spacing.xs),
          child: TableCalendar<DayPart>(
            firstDay: today,
            lastDay: today.add(const Duration(days: 60)),
            focusedDay: _day,
            startingDayOfWeek: StartingDayOfWeek.monday,
            availableCalendarFormats: const {CalendarFormat.month: 'Month'},
            headerStyle: calendarHeaderStyle,
            calendarStyle: CalendarStyle(
              selectedDecoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
              todayDecoration: BoxDecoration(
                border: Border.all(color: scheme.primary),
                shape: BoxShape.circle,
              ),
              todayTextStyle: TextStyle(color: scheme.onSurface),
              markerDecoration: BoxDecoration(
                color: scheme.secondary,
                shape: BoxShape.circle,
              ),
            ),
            calendarBuilders: const CalendarBuilders(
              headerTitleBuilder: calendarMonthTitle,
            ),
            eventLoader: (day) => [...?_slots[_key(day)]],
            selectedDayPredicate: (day) => DateUtils.isSameDay(day, _day),
            onDaySelected: (selected, _) =>
                setState(() => _day = DateUtils.dateOnly(selected)),
          ),
        ),
        const SizedBox(height: Spacing.md),
        Text(
          S.freeOn(DateFormat('EEEE d MMMM').format(_day)),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: Spacing.sm),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.sm,
          children: [
            for (final p in DayPart.values)
              BhetChip(
                label: p.label,
                icon: switch (p) {
                  DayPart.morning => Icons.wb_twilight_rounded,
                  DayPart.afternoon => Icons.wb_sunny_outlined,
                  DayPart.evening => Icons.nights_stay_outlined,
                },
                selected: parts.contains(p),
                onSelected: (on) => _toggle(p, on),
              ),
          ],
        ),
        const SizedBox(height: Spacing.lg),
        ApiErrorBanner(error: actions.error),
        BhetButton.primary(
          label: S.saveAvailability,
          isLoading: actions.isLoading,
          onPressed: _save,
        ),
      ],
    );
  }
}
