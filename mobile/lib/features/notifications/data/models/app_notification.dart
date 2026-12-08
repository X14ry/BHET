import 'package:flutter/foundation.dart';

import 'notification_alert.dart';

/// Kinds of entries in the Notifications list.
enum AppNotificationType {
  chatMessage('CHAT_MESSAGE'),
  newConnection('NEW_CONNECTION'),
  meetup('MEETUP'),
  safetyCheckin('SAFETY_CHECKIN'),
  bookingCancelled('BOOKING_CANCELLED'),
  other('');

  const AppNotificationType(this.apiValue);

  final String apiValue;

  static AppNotificationType fromApi(Object? value) => values.firstWhere(
    (t) => t.apiValue == value && t != other,
    orElse: () => other,
  );
}

/// One entry of `GET /me/notifications` (docs/API.md -> Notifications).
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.read,
    required this.createdAt,
    this.connectionId,
    this.meetupId,
    this.bookingId,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as int,
        type: AppNotificationType.fromApi(json['type']),
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        read: json['read'] as bool? ?? false,
        createdAt: DateTime.parse(json['createdAt'] as String),
        connectionId: json['connectionId'] as int?,
        meetupId: json['meetupId'] as int?,
        bookingId: json['bookingId'] as int?,
      );

  final int id;
  final AppNotificationType type;
  final String title;
  final String body;
  final bool read;
  final DateTime createdAt;
  final int? connectionId;
  final int? meetupId;
  final int? bookingId;

  /// The screen a tap opens: the same mapping as a push.
  String? get route => routeForPush({
    'type': type.apiValue,
    'connectionId': ?connectionId?.toString(),
    'meetupId': ?meetupId?.toString(),
    'bookingId': ?bookingId?.toString(),
  });

  AppNotification markedRead() => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    read: true,
    createdAt: createdAt,
    connectionId: connectionId,
    meetupId: meetupId,
    bookingId: bookingId,
  );
}

/// The list plus how many are unread (for the badges).
@immutable
class NotificationFeed {
  const NotificationFeed({required this.items, required this.unreadCount});

  static const empty = NotificationFeed(items: [], unreadCount: 0);

  final List<AppNotification> items;
  final int unreadCount;
}
