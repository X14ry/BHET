import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/sharing.dart';
import '../../../../core/widgets/bhet_button.dart';
import '../../../../core/widgets/bhet_card.dart';
import '../../../../core/widgets/entry_page.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/form_widgets.dart';
import '../../../../core/widgets/price_tag.dart';
import '../../../../core/widgets/status_banner.dart';
import '../../../auth/presentation/widgets/auth_widgets.dart';
import '../../data/models/activity_models.dart';
import '../../providers/activities_providers.dart';
import '../widgets/activity_widgets.dart';

/// Booking details / receipt (Figma "Booking details", "Payment receipt"):
/// reference, status, what, when, where, who, the amount and how it was
/// paid. Share the receipt; cancel while allowed; check a pending payment.
class BookingDetailScreen extends ConsumerWidget {
  const BookingDetailScreen({super.key, required this.bookingId});

  final int bookingId;

  Future<void> _cancel(BuildContext context, WidgetRef ref, Booking b) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(S.cancelBookingQuestion),
        content: const Text(S.cancelBookingBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(S.keepBooking),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(S.cancelBooking),
          ),
        ],
      ),
    );
    if (sure != true) return;
    final done = await ref.read(bookingActionsProvider.notifier).cancel(b);
    if (done != null && context.mounted) {
      showAppSnackBar(context, S.bookingCancelled);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final booking = ref.watch(bookingDetailProvider(bookingId));
    final actions = ref.watch(bookingActionsProvider);
    return booking.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorState.from(
          error,
          onRetry: () => ref.invalidate(bookingDetailProvider(bookingId)),
        ),
      ),
      data: (b) => EntryPage(
        eyebrow: S.receipt,
        title: S.bookingDetails,
        actions: [
          IconButton(
            tooltip: S.shareReceipt,
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => ref.read(textSharerProvider)(
              S.receiptText(
                b.activityTitle,
                b.reference,
                sessionLabel(b.startsAt),
                '${b.place}, ${b.venueCity}',
                S.rupees(b.amountNpr),
              ),
            ),
          ),
        ],
        children: [
          ApiErrorBanner(error: actions.error),
          if (b.status == BookingStatus.cancelled && b.cancelledByBhet) ...[
            StatusBanner(
              kind: StatusKind.info,
              message: S.cancelledByBhet(
                b.cancelReason,
                paid: b.payment?.status == PaymentStatus.complete,
              ),
            ),
            const SizedBox(height: Spacing.sm),
          ],
          if (b.status == BookingStatus.pendingPayment) ...[
            const StatusBanner(
              kind: StatusKind.warning,
              message: S.paymentPending,
            ),
            const SizedBox(height: Spacing.sm),
          ],
          _Receipt(booking: b),
          const SizedBox(height: Spacing.lg),
          if (b.status == BookingStatus.pendingPayment &&
              b.payment != null) ...[
            BhetButton.secondary(
              label: S.checkPayment,
              icon: Icons.refresh_rounded,
              isLoading: actions.isLoading,
              onPressed: () =>
                  ref.read(bookingActionsProvider.notifier).checkPayment(b),
            ),
            const SizedBox(height: Spacing.sm),
          ],
          BhetButton.outline(
            label: S.shareReceipt,
            icon: Icons.ios_share_rounded,
            onPressed: () => ref.read(textSharerProvider)(
              S.receiptText(
                b.activityTitle,
                b.reference,
                sessionLabel(b.startsAt),
                '${b.place}, ${b.venueCity}',
                S.rupees(b.amountNpr),
              ),
            ),
          ),
          if (b.canCancel) ...[
            const SizedBox(height: Spacing.sm),
            BhetButton.danger(
              label: S.cancelBooking,
              icon: Icons.event_busy_outlined,
              isLoading: actions.isLoading,
              onPressed: () => _cancel(context, ref, b),
            ),
            const SizedBox(height: Spacing.sm),
            Text(S.cancelRule, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

class _Receipt extends StatelessWidget {
  const _Receipt({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = booking;
    final payment = b.payment;

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );

    return BhetCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  b.activityTitle,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              BookingStatusBadge(status: b.status),
            ],
          ),
          const Divider(height: Spacing.lg),
          row(S.reference, b.reference),
          row(S.when, sessionLabel(b.startsAt)),
          row(S.where, '${b.place}, ${b.venueCity}'),
          if (b.attendeeName != null) row(S.who, b.attendeeName!),
          if (b.contactPhone != null) row(S.bookingPhone, b.contactPhone!),
          if (b.notes != null) row(S.bookingNotes, b.notes!),
          if (payment != null) ...[
            row(S.paidWith, payment.method.label),
            if (payment.providerRef != null)
              row(S.paymentRef, payment.providerRef!),
            if (payment.paidAt != null)
              row(
                S.paidAt,
                DateFormat('d MMM y, h:mm a').format(payment.paidAt!.toLocal()),
              ),
          ],
          const Divider(height: Spacing.lg),
          Row(
            children: [
              Expanded(
                child: Text(S.total, style: theme.textTheme.titleMedium),
              ),
              PriceTag(amount: b.amountNpr, large: true),
            ],
          ),
        ],
      ),
    );
  }
}
