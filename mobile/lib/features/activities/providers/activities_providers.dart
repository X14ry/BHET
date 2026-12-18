import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/flavor.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/submit_notifier.dart';
import '../../auth/providers/auth_controller.dart';
import '../data/models/activity_models.dart';
import '../data/repository/activities_repository.dart';
import '../data/repository/esewa_launcher.dart';

/// The Activities list filter: a category (null = all) and "fits my time".
@immutable
class ActivityFilter {
  const ActivityFilter({this.category, this.fitsMyTime = false});

  final ActivityCategory? category;
  final bool fitsMyTime;

  @override
  bool operator ==(Object other) =>
      other is ActivityFilter &&
      other.category == category &&
      other.fitsMyTime == fitsMyTime;

  @override
  int get hashCode => Object.hash(category, fitsMyTime);
}

class ActivityFilterController extends Notifier<ActivityFilter> {
  @override
  ActivityFilter build() => const ActivityFilter();

  void setCategory(ActivityCategory? category) =>
      state = ActivityFilter(category: category, fitsMyTime: state.fitsMyTime);

  void setFitsMyTime(bool value) =>
      state = ActivityFilter(category: state.category, fitsMyTime: value);
}

final activityFilterProvider =
    NotifierProvider<ActivityFilterController, ActivityFilter>(
      ActivityFilterController.new,
    );

ActivitiesRepository _repo(Ref ref) => ref.read(activitiesRepositoryProvider);

final activitiesProvider = FutureProvider.autoDispose<List<Activity>>((ref) {
  ref.watch(sessionUserIdProvider);
  final filter = ref.watch(activityFilterProvider);
  return _repo(ref)
      .list(category: filter.category, fitsMyTime: filter.fitsMyTime);
});

final activityDetailProvider = FutureProvider.autoDispose.family<Activity, int>(
  (ref, id) => _repo(ref).get(id),
);

final myBookingsProvider = FutureProvider.autoDispose<List<Booking>>((ref) {
  ref.watch(sessionUserIdProvider);
  return _repo(ref).bookings();
});

final bookingDetailProvider = FutureProvider.autoDispose.family<Booking, int>(
  (ref, id) => _repo(ref).booking(id),
);

final walletProvider = FutureProvider.autoDispose<Wallet>((ref) {
  ref.watch(sessionUserIdProvider);
  return _repo(ref).wallet();
});

final availabilityProvider =
    FutureProvider.autoDispose<Map<String, Set<DayPart>>>((ref) {
      ref.watch(sessionUserIdProvider);
      return _repo(ref).availability();
    });

/// After money or places change, every list showing them reloads.
void refreshBookingData(Ref ref, {int? activityId, int? bookingId}) {
  ref
    ..invalidate(activitiesProvider)
    ..invalidate(myBookingsProvider)
    ..invalidate(walletProvider);
  if (activityId != null) ref.invalidate(activityDetailProvider(activityId));
  if (bookingId != null) ref.invalidate(bookingDetailProvider(bookingId));
}

/// Runs an eSewa payment: opens the page, then asks the server to check it
/// with eSewa (whatever the page said). Returns the payment as the server
/// now sees it.
Future<Payment> payWithEsewa(
  Ref ref,
  BuildContext context, {
  required int paymentId,
  required EsewaCheckout checkout,
}) async {
  final back = await ref.read(esewaLauncherProvider).open(context, checkout);
  if (kPaymentSimulator && back.outcome == EsewaOutcome.simulated) {
    return _repo(ref).simulatePayment(paymentId);
  }
  return _repo(ref).verifyPayment(
    paymentId,
    data: back.data,
    outcome: switch (back.outcome) {
      EsewaOutcome.success => 'success',
      EsewaOutcome.failure => 'failure',
      EsewaOutcome.closed || EsewaOutcome.simulated => null,
    },
  );
}

/// The Pay step: books, and pays with eSewa when needed.
class BookingSubmitter extends SubmitNotifier<Booking> {
  Future<Booking?> book(
    BuildContext context, {
    required Activity activity,
    required DateTime startsAt,
    required String attendeeName,
    required PaymentMethod method,
    String? contactPhone,
    String? notes,
  }) => run(() async {
    final result = await _repo(ref).book(
      activityId: activity.id,
      startsAt: startsAt,
      attendeeName: attendeeName,
      method: method,
      contactPhone: contactPhone,
      notes: notes,
    );
    var booking = result.booking;
    final checkout = result.checkout;
    final payment = booking.payment;
    if (checkout != null && payment != null && context.mounted) {
      final paid = await payWithEsewa(
        ref,
        context,
        paymentId: payment.id,
        checkout: checkout,
      );
      booking = await _repo(ref).booking(booking.id);
      if (paid.status != PaymentStatus.complete) {
        refreshBookingData(ref, activityId: activity.id);
        throw ApiException(
          kind: ApiErrorKind.unknown,
          code: paid.status == PaymentStatus.failed
              ? 'PAYMENT_FAILED'
              : 'PAYMENT_PENDING',
          message: paid.status == PaymentStatus.failed
              ? 'Payment not completed. Nothing was charged.'
              : 'eSewa has not confirmed the payment yet. '
                    'Your booking is in Bookings; check it again in a moment.',
        );
      }
    }
    refreshBookingData(ref, activityId: activity.id, bookingId: booking.id);
    return booking;
  });
}

final bookingSubmitterProvider =
    NotifierProvider.autoDispose<BookingSubmitter, AsyncValue<Booking?>>(
      BookingSubmitter.new,
    );

/// Cancel, check payment, top up, save availability.
class BookingActions extends SubmitNotifier<Object> {
  Future<Object?> cancel(Booking booking) => run(() async {
    final result = await _repo(ref).cancel(booking.id);
    refreshBookingData(
      ref,
      activityId: booking.activityId,
      bookingId: booking.id,
    );
    return result;
  });

  Future<Object?> checkPayment(Booking booking) => run(() async {
    final payment = booking.payment;
    if (payment == null) return booking;
    final result = await _repo(ref).verifyPayment(payment.id);
    refreshBookingData(
      ref,
      activityId: booking.activityId,
      bookingId: booking.id,
    );
    return result;
  });

  /// Returns the payment after eSewa (COMPLETE when the wallet was credited).
  Future<Object?> topUp(BuildContext context, int amountNpr) => run(() async {
    final (payment, checkout) = await _repo(ref).topUp(amountNpr);
    if (!context.mounted) return payment;
    final result = await payWithEsewa(
      ref,
      context,
      paymentId: payment.id,
      checkout: checkout,
    );
    ref.invalidate(walletProvider);
    return result;
  });

  Future<Object?> saveAvailability(Map<String, Set<DayPart>> slots) =>
      run(() async {
        await _repo(ref).saveAvailability(slots);
        ref
          ..invalidate(availabilityProvider)
          ..invalidate(activitiesProvider);
        return slots;
      });
}

final bookingActionsProvider =
    NotifierProvider.autoDispose<BookingActions, AsyncValue<Object?>>(
      BookingActions.new,
    );
