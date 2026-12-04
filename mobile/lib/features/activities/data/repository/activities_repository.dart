import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/activity_models.dart';

/// Activities, bookings, availability, the wallet and payments
/// (docs/API.md -> Activities and bookings, Payments and wallet).
class ActivitiesRepository {
  ActivitiesRepository(this._dio);

  final Dio _dio;

  static Map<String, dynamic> _data(Response<dynamic> response) =>
      (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;

  static List<dynamic> _list(Response<dynamic> response) =>
      (response.data as Map<String, dynamic>)['data'] as List<dynamic>;

  Future<List<Activity>> list({
    ActivityCategory? category,
    bool fitsMyTime = false,
  }) => apiCall(() async {
    final response = await _dio.get<dynamic>(
      '/activities',
      queryParameters: {
        'category': ?category?.apiValue,
        if (fitsMyTime) 'fitsMyTime': 'true',
      },
    );
    return [
      for (final item in _list(response))
        Activity.fromJson(item as Map<String, dynamic>),
    ];
  });

  Future<Activity> get(int id) => apiCall(
    () async =>
        Activity.fromJson(_data(await _dio.get<dynamic>('/activities/$id'))),
  );

  Future<BookingResult> book({
    required int activityId,
    required DateTime startsAt,
    required String attendeeName,
    required PaymentMethod method,
    String? contactPhone,
    String? notes,
  }) => apiCall(() async {
    String? clean(String? v) {
      final t = v?.trim();
      return t == null || t.isEmpty ? null : t;
    }

    final data = _data(
      await _dio.post<dynamic>(
        '/activities/$activityId/bookings',
        data: {
          'startsAt': startsAt.toUtc().toIso8601String(),
          'attendeeName': attendeeName.trim(),
          'contactPhone': ?clean(contactPhone),
          'notes': ?clean(notes),
          'consent': true,
          'method': method.apiValue,
        },
      ),
    );
    return BookingResult(
      booking: Booking.fromJson(data['booking'] as Map<String, dynamic>),
      checkout: data['checkout'] == null
          ? null
          : EsewaCheckout.fromJson(data['checkout'] as Map<String, dynamic>),
    );
  });

  Future<List<Booking>> bookings() => apiCall(() async {
    final response = await _dio.get<dynamic>('/me/bookings');
    return [
      for (final item in _list(response))
        Booking.fromJson(item as Map<String, dynamic>),
    ];
  });

  Future<Booking> booking(int id) => apiCall(
    () async =>
        Booking.fromJson(_data(await _dio.get<dynamic>('/me/bookings/$id'))),
  );

  Future<Booking> cancel(int id) => apiCall(
    () async => Booking.fromJson(
      _data(await _dio.post<dynamic>('/me/bookings/$id/cancel')),
    ),
  );

  /// Day ("YYYY-MM-DD") -> free parts.
  Future<Map<String, Set<DayPart>>> availability() => apiCall(() async {
    final data = _data(await _dio.get<dynamic>('/me/availability'));
    final result = <String, Set<DayPart>>{};
    for (final slot in data['slots'] as List) {
      final s = slot as Map<String, dynamic>;
      final part = DayPart.fromApi(s['part']);
      if (part != null) {
        (result[s['date'] as String] ??= <DayPart>{}).add(part);
      }
    }
    return result;
  });

  Future<void> saveAvailability(Map<String, Set<DayPart>> slots) => apiCall(
    () => _dio.put<dynamic>(
      '/me/availability',
      data: {
        'slots': [
          for (final entry in slots.entries)
            for (final part in entry.value)
              {'date': entry.key, 'part': part.apiValue},
        ],
      },
    ),
  );

  Future<Wallet> wallet() => apiCall(
    () async => Wallet.fromJson(_data(await _dio.get<dynamic>('/me/wallet'))),
  );

  /// Starts an eSewa top-up: the payment and its form.
  Future<(Payment, EsewaCheckout)> topUp(int amountNpr) => apiCall(() async {
    final data = _data(
      await _dio.post<dynamic>(
        '/me/wallet/top-up',
        data: {'amountNpr': amountNpr},
      ),
    );
    return (
      Payment.fromJson(data['payment'] as Map<String, dynamic>),
      EsewaCheckout.fromJson(data['checkout'] as Map<String, dynamic>),
    );
  });

  /// Test mode only: completes the payment without eSewa (403 when the
  /// server is in live mode).
  Future<Payment> simulatePayment(int paymentId) => apiCall(
    () async => Payment.fromJson(
      _data(await _dio.post<dynamic>('/me/payments/$paymentId/simulate')),
    ),
  );

  /// Asks the server to check a payment with eSewa.
  Future<Payment> verifyPayment(
    int paymentId, {
    String? data,
    String? outcome,
  }) => apiCall(
    () async => Payment.fromJson(
      _data(
        await _dio.post<dynamic>(
          '/me/payments/$paymentId/verify',
          data: {'data': ?data, 'outcome': ?outcome},
        ),
      ),
    ),
  );
}

final activitiesRepositoryProvider = Provider<ActivitiesRepository>(
  (ref) => ActivitiesRepository(ref.watch(dioProvider)),
);
