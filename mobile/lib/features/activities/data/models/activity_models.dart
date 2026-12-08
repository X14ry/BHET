import 'package:flutter/foundation.dart';

DateTime? _date(Object? value) =>
    value is String ? DateTime.parse(value) : null;

/// Activity categories (docs/API.md -> Activities and bookings).
enum ActivityCategory {
  outdoors('OUTDOORS', 'Outdoors'),
  food('FOOD', 'Food and drink'),
  games('GAMES', 'Games'),
  culture('CULTURE', 'Culture'),
  sports('SPORTS', 'Sports');

  const ActivityCategory(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static ActivityCategory fromApi(Object? value) => values.firstWhere(
    (c) => c.apiValue == value,
    orElse: () => ActivityCategory.outdoors,
  );
}

@immutable
class ActivityVenue {
  const ActivityVenue({
    required this.id,
    required this.name,
    required this.area,
    required this.city,
    this.publicNote,
    this.latitude,
    this.longitude,
  });

  factory ActivityVenue.fromJson(Map<String, dynamic> json) => ActivityVenue(
    id: json['id'] as int,
    name: json['name'] as String,
    area: json['area'] as String? ?? '',
    city: json['city'] as String? ?? '',
    publicNote: json['publicNote'] as String?,
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
  );

  final int id;
  final String name;
  final String area;
  final String city;
  final String? publicNote;
  final double? latitude;
  final double? longitude;

  String get place => area.isEmpty ? name : '$name, $area';
  bool get hasPin => latitude != null && longitude != null;
}

@immutable
class ActivitySession {
  const ActivitySession({
    required this.startsAt,
    required this.spotsLeft,
    this.fitsMyTime = false,
  });

  factory ActivitySession.fromJson(Map<String, dynamic> json) =>
      ActivitySession(
        startsAt: DateTime.parse(json['startsAt'] as String),
        spotsLeft: json['spotsLeft'] as int? ?? 0,
        fitsMyTime: json['fitsMyTime'] as bool? ?? false,
      );

  final DateTime startsAt;
  final int spotsLeft;
  final bool fitsMyTime;

  bool get isFull => spotsLeft <= 0;
}

@immutable
class PersonGoing {
  const PersonGoing({
    required this.userId,
    required this.displayName,
    this.photoUrl,
  });

  factory PersonGoing.fromJson(Map<String, dynamic> json) => PersonGoing(
    userId: json['userId'] as int,
    displayName: json['displayName'] as String? ?? '',
    photoUrl: json['photoUrl'] as String?,
  );

  final int userId;
  final String displayName;
  final String? photoUrl;
}

/// `GET /activities` (summary) and `GET /activities/:id` (with detail).
@immutable
class Activity {
  const Activity({
    required this.id,
    required this.title,
    required this.summary,
    required this.category,
    required this.hostName,
    required this.priceNpr,
    required this.capacity,
    required this.durationMinutes,
    required this.venue,
    required this.goingCount,
    required this.fitsMyTime,
    this.imageKey,
    this.nextSession,
    this.description,
    this.sessions = const [],
    this.connectionsGoing = const [],
    this.myBookingIds = const [],
  });

  factory Activity.fromJson(Map<String, dynamic> json) => Activity(
    id: json['id'] as int,
    title: json['title'] as String,
    summary: json['summary'] as String? ?? '',
    category: ActivityCategory.fromApi(json['category']),
    hostName: json['hostName'] as String? ?? '',
    priceNpr: json['priceNpr'] as int? ?? 0,
    capacity: json['capacity'] as int? ?? 0,
    durationMinutes: json['durationMinutes'] as int? ?? 60,
    venue: ActivityVenue.fromJson(json['venue'] as Map<String, dynamic>),
    goingCount: json['goingCount'] as int? ?? 0,
    fitsMyTime: json['fitsMyTime'] as bool? ?? false,
    imageKey: json['imageKey'] as String?,
    nextSession: json['nextSession'] == null
        ? null
        : ActivitySession.fromJson(json['nextSession'] as Map<String, dynamic>),
    description: json['description'] as String?,
    sessions: [
      for (final s in json['sessions'] as List? ?? const [])
        ActivitySession.fromJson(s as Map<String, dynamic>),
    ],
    connectionsGoing: [
      for (final p in json['connectionsGoing'] as List? ?? const [])
        PersonGoing.fromJson(p as Map<String, dynamic>),
    ],
    myBookingIds: [
      for (final b in json['myBookings'] as List? ?? const [])
        (b as Map<String, dynamic>)['id'] as int,
    ],
  );

  final int id;
  final String title;
  final String summary;
  final ActivityCategory category;
  final String hostName;
  final int priceNpr;
  final int capacity;
  final int durationMinutes;
  final ActivityVenue venue;
  final int goingCount;
  final bool fitsMyTime;
  final String? imageKey;
  final ActivitySession? nextSession;
  final String? description;
  final List<ActivitySession> sessions;
  final List<PersonGoing> connectionsGoing;
  final List<int> myBookingIds;

  bool get isFree => priceNpr == 0;
}

/// The signed eSewa form to post from a WebView (docs/API.md -> Payments).
@immutable
class EsewaCheckout {
  const EsewaCheckout({
    required this.formUrl,
    required this.successUrl,
    required this.failureUrl,
    required this.fields,
    required this.testMode,
  });

  factory EsewaCheckout.fromJson(Map<String, dynamic> json) => EsewaCheckout(
    formUrl: json['formUrl'] as String,
    successUrl: json['successUrl'] as String,
    failureUrl: json['failureUrl'] as String,
    fields: (json['fields'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(k, '$v'),
    ),
    testMode: json['testMode'] as bool? ?? false,
  );

  final String formUrl;
  final String successUrl;
  final String failureUrl;
  final Map<String, String> fields;
  final bool testMode;
}

enum PaymentStatus {
  pending('PENDING'),
  complete('COMPLETE'),
  failed('FAILED');

  const PaymentStatus(this.apiValue);

  final String apiValue;

  static PaymentStatus fromApi(Object? value) => values.firstWhere(
    (s) => s.apiValue == value,
    orElse: () => PaymentStatus.pending,
  );
}

enum PaymentMethod {
  free('FREE', 'Free'),
  wallet('WALLET', 'BHET wallet'),
  esewa('ESEWA', 'eSewa');

  const PaymentMethod(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PaymentMethod fromApi(Object? value) => values.firstWhere(
    (m) => m.apiValue == value,
    orElse: () => PaymentMethod.esewa,
  );
}

@immutable
class Payment {
  const Payment({
    required this.id,
    required this.method,
    required this.status,
    this.amountNpr = 0,
    this.providerRef,
    this.transactionUuid,
    this.paidAt,
  });

  factory Payment.fromJson(Map<String, dynamic> json) => Payment(
    id: json['id'] as int,
    method: PaymentMethod.fromApi(json['method']),
    status: PaymentStatus.fromApi(json['status']),
    amountNpr: json['amountNpr'] as int? ?? 0,
    providerRef: json['providerRef'] as String?,
    transactionUuid: json['transactionUuid'] as String?,
    paidAt: _date(json['paidAt'] ?? json['completedAt']),
  );

  final int id;
  final PaymentMethod method;
  final PaymentStatus status;
  final int amountNpr;
  final String? providerRef;
  final String? transactionUuid;
  final DateTime? paidAt;
}

enum BookingStatus {
  pendingPayment('PENDING_PAYMENT', 'Payment pending'),
  confirmed('CONFIRMED', 'Confirmed'),
  cancelled('CANCELLED', 'Cancelled'),
  expired('EXPIRED', 'Expired');

  const BookingStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static BookingStatus fromApi(Object? value) => values.firstWhere(
    (s) => s.apiValue == value,
    orElse: () => BookingStatus.cancelled,
  );
}

@immutable
class Booking {
  const Booking({
    required this.id,
    required this.reference,
    required this.status,
    required this.startsAt,
    required this.amountNpr,
    required this.activityId,
    required this.activityTitle,
    required this.category,
    required this.durationMinutes,
    required this.venueName,
    required this.venueArea,
    required this.venueCity,
    required this.canCancel,
    this.cancelledByBhet = false,
    this.cancelReason,
    this.payment,
    this.attendeeName,
    this.contactPhone,
    this.notes,
    this.confirmedAt,
    this.createdAt,
  });

  factory Booking.fromJson(Map<String, dynamic> json) {
    final activity = json['activity'] as Map<String, dynamic>;
    final venue = json['venue'] as Map<String, dynamic>;
    return Booking(
      id: json['id'] as int,
      reference: json['reference'] as String,
      status: BookingStatus.fromApi(json['status']),
      startsAt: DateTime.parse(json['startsAt'] as String),
      amountNpr: json['amountNpr'] as int? ?? 0,
      activityId: activity['id'] as int,
      activityTitle: activity['title'] as String,
      category: ActivityCategory.fromApi(activity['category']),
      durationMinutes: activity['durationMinutes'] as int? ?? 60,
      venueName: venue['name'] as String,
      venueArea: venue['area'] as String? ?? '',
      venueCity: venue['city'] as String? ?? '',
      canCancel: json['canCancel'] as bool? ?? false,
      cancelledByBhet: json['cancelledByBhet'] as bool? ?? false,
      cancelReason: json['cancelReason'] as String?,
      payment: json['payment'] == null
          ? null
          : Payment.fromJson(json['payment'] as Map<String, dynamic>),
      attendeeName: json['attendeeName'] as String?,
      contactPhone: json['contactPhone'] as String?,
      notes: json['notes'] as String?,
      confirmedAt: _date(json['confirmedAt']),
      createdAt: _date(json['createdAt']),
    );
  }

  final int id;
  final String reference;
  final BookingStatus status;
  final DateTime startsAt;
  final int amountNpr;
  final int activityId;
  final String activityTitle;
  final ActivityCategory category;
  final int durationMinutes;
  final String venueName;
  final String venueArea;
  final String venueCity;
  final bool canCancel;

  /// A moderator cancelled it (for example the whole session), with the
  /// reason they gave, if any. A paid place is then refunded to the wallet.
  final bool cancelledByBhet;
  final String? cancelReason;
  final Payment? payment;
  final String? attendeeName;
  final String? contactPhone;
  final String? notes;
  final DateTime? confirmedAt;
  final DateTime? createdAt;

  String get place => venueArea.isEmpty ? venueName : '$venueName, $venueArea';
  bool get isUpcoming =>
      startsAt.isAfter(DateTime.now()) &&
      (status == BookingStatus.confirmed ||
          status == BookingStatus.pendingPayment);
}

/// `POST /activities/:id/bookings`: the booking, plus the eSewa form when
/// it waits for an eSewa payment.
@immutable
class BookingResult {
  const BookingResult({required this.booking, this.checkout});

  final Booking booking;
  final EsewaCheckout? checkout;
}

enum WalletEntryType { topUp, payment, refund }

@immutable
class WalletEntry {
  const WalletEntry({
    required this.id,
    required this.type,
    required this.amountNpr,
    required this.description,
    required this.createdAt,
  });

  factory WalletEntry.fromJson(Map<String, dynamic> json) => WalletEntry(
    id: json['id'] as int,
    type: switch (json['type']) {
      'TOP_UP' => WalletEntryType.topUp,
      'REFUND' => WalletEntryType.refund,
      _ => WalletEntryType.payment,
    },
    amountNpr: json['amountNpr'] as int? ?? 0,
    description: json['description'] as String? ?? '',
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  final int id;
  final WalletEntryType type;
  final int amountNpr;
  final String description;
  final DateTime createdAt;
}

@immutable
class Wallet {
  const Wallet({
    required this.balanceNpr,
    required this.testMode,
    required this.entries,
  });

  factory Wallet.fromJson(Map<String, dynamic> json) => Wallet(
    balanceNpr: json['balanceNpr'] as int? ?? 0,
    testMode: json['paymentMode'] != 'LIVE',
    entries: [
      for (final t in json['transactions'] as List? ?? const [])
        WalletEntry.fromJson(t as Map<String, dynamic>),
    ],
  );

  final int balanceNpr;
  final bool testMode;
  final List<WalletEntry> entries;
}

/// Parts of the day for "when I'm free" (Nepal time).
enum DayPart {
  morning('MORNING', 'Morning'),
  afternoon('AFTERNOON', 'Afternoon'),
  evening('EVENING', 'Evening');

  const DayPart(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static DayPart? fromApi(Object? value) {
    for (final p in values) {
      if (p.apiValue == value) return p;
    }
    return null;
  }
}
