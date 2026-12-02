import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/widgets/activity_art.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/bhet_chip.dart';
import '../../../../core/widgets/bhet_text_field.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/link_tile.dart';
import '../../../../core/widgets/price_tag.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../../core/widgets/step_progress.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../../profile/providers/profile_providers.dart';
import '../../data/models/activity_models.dart';
import '../../providers/activities_providers.dart';
import '../widgets/activity_widgets.dart';

/// Booking (Figma "Enrollment form" + "Activity / Time / Place / Pay"):
///
/// 1. Activity: what you book and your details (name, phone, notes, consent).
/// 2. Time: a calendar of the days with sessions, then a time.
/// 3. Place: the meeting point on a map.
/// 4. Pay: the summary and how to pay (free, wallet or eSewa).
///
/// Back goes to the previous step; earlier steps can be tapped.
class BookingFlowScreen extends ConsumerWidget {
  const BookingFlowScreen({super.key, required this.activityId});

  final int activityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(activityDetailProvider(activityId));
    return activity.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState.from(
          error,
          onRetry: () => ref.invalidate(activityDetailProvider(activityId)),
        ),
      ),
      data: (a) => _BookingFlow(activity: a),
    );
  }
}

class _BookingFlow extends ConsumerStatefulWidget {
  const _BookingFlow({required this.activity});

  final Activity activity;

  @override
  ConsumerState<_BookingFlow> createState() => _BookingFlowState();
}

class _BookingFlowState extends ConsumerState<_BookingFlow> {
  static const _steps = [S.stepActivity, S.stepTime, S.stepPlace, S.stepPay];

  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  final _phone = TextEditingController();
  final _notes = TextEditingController();
  bool _consent = false;
  bool _showConsentError = false;
  bool _showTimeError = false;
  int _step = 0;
  DateTime? _day;
  ActivitySession? _session;
  PaymentMethod? _method;

  Activity get _a => widget.activity;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    // Your profile name, as soon as it is known (unless you typed one).
    ref.listenManual(meControllerProvider, (_, next) {
      final name = next.value?.displayName;
      if (name != null && _name.text.isEmpty) _name.text = name;
    }, fireImmediately: true);
    // Start on the first day with places left.
    final first = _a.sessions.where((s) => !s.isFull).firstOrNull;
    if (first != null) _day = DateUtils.dateOnly(first.startsAt.toLocal());
    _method = _a.isFree ? PaymentMethod.free : null;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  List<ActivitySession> _sessionsOn(DateTime day) => [
    for (final s in _a.sessions)
      if (DateUtils.isSameDay(s.startsAt.toLocal(), day)) s,
  ];

  void _next() {
    switch (_step) {
      case 0:
        final valid = _form.currentState?.validate() ?? false;
        setState(() => _showConsentError = !_consent);
        if (!valid || !_consent) return;
      case 1:
        setState(() => _showTimeError = _session == null);
        if (_session == null) return;
    }
    setState(() => _step += 1);
  }

  Future<void> _submit() async {
    final session = _session;
    final method = _method;
    if (session == null || method == null) return;
    final booking = await ref
        .read(bookingSubmitterProvider.notifier)
        .book(
          context,
          activity: _a,
          startsAt: session.startsAt,
          attendeeName: _name.text,
          method: method,
          contactPhone: _phone.text,
          notes: _notes.text,
        );
    if (booking == null || !mounted) return;
    context.pushReplacement(AppRoutes.bookingConfirmed(booking.id));
  }

  @override
  Widget build(BuildContext context) {
    final submitting = ref.watch(bookingSubmitterProvider).isLoading;
    return PopScope(
      canPop: _step == 0 && !submitting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0 && !submitting) setState(() => _step -= 1);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.md,
                0,
                Spacing.md,
                Spacing.sm,
              ),
              child: StepTabs(
                steps: _steps,
                current: _step,
                onStepTapped: submitting
                    ? null
                    : (i) {
                        if (i < _step) setState(() => _step = i);
                      },
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.lg,
                  Spacing.sm,
                  Spacing.lg,
                  Spacing.lg,
                ),
                child: switch (_step) {
                  0 => _activityStep(context),
                  1 => _timeStep(context),
                  2 => _placeStep(context),
                  _ => _payStep(context),
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Spacing.lg,
                  Spacing.sm,
                  Spacing.lg,
                  Spacing.md,
                ),
                child: _step < 3
                    ? BhetButton.primary(
                        label: S.continueLabel,
                        onPressed: _next,
                      )
                    : BhetButton.primary(
                        label: switch (_method) {
                          PaymentMethod.free => S.confirmBooking,
                          PaymentMethod.wallet => S.payAmount(_a.priceNpr),
                          PaymentMethod.esewa => S.payWithEsewa,
                          null => S.paymentMethod,
                        },
                        icon: _method == PaymentMethod.free
                            ? Icons.check_rounded
                            : Icons.lock_outline_rounded,
                        isLoading: submitting,
                        onPressed: _method == null ? null : _submit,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(BuildContext context) {
    final theme = Theme.of(context);
    return BhetCard(
      padding: const EdgeInsets.all(Spacing.sm + 4),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: Radii.inputAll,
            child: SizedBox.square(
              dimension: 64,
              child: ActivityArt(kind: _a.category.apiValue, iconSize: 30),
            ),
          ),
          const SizedBox(width: Spacing.sm + 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _a.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${_a.venue.place} · ${S.durationMinutes(_a.durationMinutes)}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: Spacing.xs),
                PriceTag(amount: _a.priceNpr),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _activityStep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _summaryCard(context),
          const SectionHeader(title: S.enrollmentTitle),
          BhetTextField(
            controller: _name,
            label: S.attendeeName,
            textCapitalization: TextCapitalization.words,
            maxLength: 60,
            validator: (v) => (v ?? '').trim().isEmpty ? S.nameRequired : null,
          ),
          const SizedBox(height: Spacing.sm),
          BhetTextField(
            controller: _phone,
            label: S.bookingPhone,
            helperText: S.contactPhoneHelp,
            keyboardType: TextInputType.phone,
            maxLength: 20,
          ),
          const SizedBox(height: Spacing.sm),
          BhetTextField(
            controller: _notes,
            label: S.bookingNotes,
            minLines: 2,
            maxLines: 4,
            maxLength: 300,
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: Spacing.sm),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _consent,
            onChanged: (v) => setState(() {
              _consent = v ?? false;
              if (_consent) _showConsentError = false;
            }),
            title: const Text(S.bookingConsent),
            subtitle: _showConsentError
                ? Text(S.consentRequired, style: TextStyle(color: scheme.error))
                : null,
          ),
        ],
      ),
    );
  }

  Widget _timeStep(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = DateUtils.dateOnly(DateTime.now());
    final lastSession = _a.sessions.isEmpty
        ? today
        : DateUtils.dateOnly(_a.sessions.last.startsAt.toLocal());
    final last = lastSession.isBefore(today) ? today : lastSession;
    final focused = _day ?? today;
    final daySessions = _day == null
        ? const <ActivitySession>[]
        : _sessionsOn(_day!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: S.chooseDay),
        BhetCard(
          padding: const EdgeInsets.all(Spacing.xs),
          child: TableCalendar<ActivitySession>(
            firstDay: today,
            lastDay: last,
            focusedDay: focused.isAfter(last) ? last : focused,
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
              disabledTextStyle: TextStyle(color: scheme.outline),
            ),
            enabledDayPredicate: (day) =>
                _sessionsOn(day).any((s) => !s.isFull),
            calendarBuilders: const CalendarBuilders(
              headerTitleBuilder: calendarMonthTitle,
            ),
            eventLoader: _sessionsOn,
            selectedDayPredicate: (day) =>
                _day != null && DateUtils.isSameDay(day, _day),
            onDaySelected: (selected, _) => setState(() {
              _day = DateUtils.dateOnly(selected);
              _session = null;
            }),
          ),
        ),
        const SectionHeader(title: S.chooseTime),
        if (_showTimeError && _session == null) ...[
          const StatusBanner(
            kind: StatusKind.error,
            message: S.chooseSessionFirst,
          ),
          const SizedBox(height: Spacing.sm),
        ],
        if (daySessions.isEmpty)
          Text(S.chooseSessionFirst, style: theme.textTheme.bodyMedium)
        else ...[
          Text(dayLabel(_day!), style: theme.textTheme.titleSmall),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              for (final s in daySessions)
                BhetChip(
                  label:
                      '${timeLabel(s.startsAt)} · ${S.spotsLeft(s.spotsLeft)}',
                  icon: s.fitsMyTime ? Icons.event_available_outlined : null,
                  tooltip: s.fitsMyTime ? S.fitsYourTime : null,
                  selected: _session?.startsAt == s.startsAt,
                  onSelected: s.isFull
                      ? null
                      : (_) => setState(() {
                          _session = s;
                          _showTimeError = false;
                        }),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _placeStep(BuildContext context) {
    final theme = Theme.of(context);
    final venue = _a.venue;
    final buildMap = ref.watch(venueMapBuilderProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: S.meetingPoint),
        if (venue.hasPin)
          ClipRRect(
            borderRadius: Radii.cardAll,
            child: SizedBox(height: 240, child: buildMap(context, venue)),
          )
        else
          const StatusBanner(kind: StatusKind.info, message: S.mapUnavailable),
        const SizedBox(height: Spacing.md),
        BhetCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.place_rounded, color: theme.colorScheme.primary),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      venue.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text('${venue.area}, ${venue.city}'),
                    if (venue.publicNote != null) ...[
                      const SizedBox(height: Spacing.xs),
                      Text(venue.publicNote!, style: theme.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        const StatusBanner(
          kind: StatusKind.info,
          message: S.exactLocationNeverShared,
        ),
      ],
    );
  }

  Widget _payStep(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(bookingSubmitterProvider);
    final session = _session!;
    final wallet = _a.isFree ? null : ref.watch(walletProvider).value;
    final balance = wallet?.balanceNpr ?? 0;
    final walletOk = balance >= _a.priceNpr;

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ApiErrorBanner(error: state.error),
        const SectionHeader(title: S.summary),
        BhetCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _a.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              row(S.when, sessionLabel(session.startsAt)),
              row(S.where, '${_a.venue.place}, ${_a.venue.city}'),
              row(S.who, _name.text.trim()),
              const Divider(),
              Row(
                children: [
                  Expanded(
                    child: Text(S.total, style: theme.textTheme.titleMedium),
                  ),
                  PriceTag(amount: _a.priceNpr, large: true),
                ],
              ),
            ],
          ),
        ),
        if (!_a.isFree) ...[
          const SectionHeader(title: S.paymentMethod),
          RadioGroup<PaymentMethod>(
            groupValue: _method,
            onChanged: (m) => setState(() => _method = m),
            child: LinkGroup(
              children: [
                RadioListTile<PaymentMethod>(
                  value: PaymentMethod.wallet,
                  enabled: walletOk,
                  secondary: Icon(
                    Icons.account_balance_wallet_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  title: const Text(S.wallet),
                  subtitle: Text(
                    walletOk
                        ? S.walletBalance(balance)
                        : '${S.walletTooLow} · ${S.walletBalance(balance)}',
                  ),
                ),
                RadioListTile<PaymentMethod>(
                  value: PaymentMethod.esewa,
                  secondary: const _EsewaMark(),
                  title: const Text(S.esewaTitle),
                  subtitle: const Text(S.esewaMethodBody),
                ),
              ],
            ),
          ),
          if (!walletOk)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => context.push(AppRoutes.wallet),
                icon: const Icon(Icons.add_rounded),
                label: const Text(S.topUp),
              ),
            ),
          if (_method == PaymentMethod.esewa && (wallet?.testMode ?? true)) ...[
            const SizedBox(height: Spacing.sm),
            const StatusBanner(kind: StatusKind.info, message: S.esewaTestMode),
          ],
        ],
        const SizedBox(height: Spacing.sm),
        Text(S.cancelRule, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// eSewa's green, as a simple mark next to the option (the word says it).
class _EsewaMark extends StatelessWidget {
  const _EsewaMark();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0xFF60BB46),
        shape: BoxShape.circle,
      ),
      child: const Text(
        'e',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 18,
        ),
      ),
    ),
  );
}
