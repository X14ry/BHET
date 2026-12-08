import 'package:flutter/foundation.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/realtime/realtime_client.dart';
import '../../../../core/router/app_router.dart';
import 'notification_preferences.dart';

/// A notification the app may show: what it is about, its text, and the
/// screen a tap opens. Texts never contain message bodies, places or
/// times, because lock screens can be seen by others (same rule as the
/// server's pushes).
@immutable
class NotificationAlert {
  const NotificationAlert({
    required this.topic,
    required this.title,
    required this.body,
    required this.route,
  });

  final NotificationTopic topic;
  final String title;
  final String body;
  final String route;

  /// One notification per screen: a newer one for the same chat or plan
  /// replaces the older one instead of piling up.
  int get id => route.hashCode & 0x7fffffff;
}

int? _int(Object? value) =>
    value is int ? value : int.tryParse(value?.toString() ?? '');

/// The screen a push opens (`data.type` + ids, docs/API.md -> Push).
String? routeForPush(Map<String, String> data) {
  final connectionId = _int(data['connectionId']);
  final meetupId = _int(data['meetupId']);
  final bookingId = _int(data['bookingId']);
  return switch (data['type']) {
    'CHAT_MESSAGE' ||
    'NEW_CONNECTION' when connectionId != null => AppRoutes.chat(connectionId),
    'MEETUP' when meetupId != null => AppRoutes.meetup(meetupId),
    'SAFETY_CHECKIN' when meetupId != null => AppRoutes.checkin(meetupId),
    'BOOKING_CANCELLED' when bookingId != null => AppRoutes.booking(bookingId),
    _ => null,
  };
}

NotificationTopic? topicForPush(String? type) => switch (type) {
  'CHAT_MESSAGE' => NotificationTopic.messages,
  'NEW_CONNECTION' => NotificationTopic.connections,
  'MEETUP' => NotificationTopic.meetups,
  'SAFETY_CHECKIN' => NotificationTopic.checkins,
  'BOOKING_CANCELLED' => NotificationTopic.bookings,
  _ => null,
};

/// What to show for a live event while the app is in the background, or
/// null for events that need no notification (my own messages, typing,
/// read receipts, my own changes to a plan...).
NotificationAlert? alertForEvent(RealtimeEvent event, int? myId) {
  final data = event.data;
  switch (event.name) {
    case 'chat:message':
      final connectionId = _int(data['connectionId']);
      if (connectionId == null || data['senderId'] == myId) return null;
      return NotificationAlert(
        topic: NotificationTopic.messages,
        title: S.notifyMessageTitle,
        body: S.notifyMessageBody,
        route: AppRoutes.chat(connectionId),
      );
    case 'connection:new':
      final connectionId = _int(data['id']);
      if (connectionId == null) return null;
      final other = data['otherUser'];
      final name = other is Map ? other['displayName'] as String? : null;
      return NotificationAlert(
        topic: NotificationTopic.connections,
        title: S.itsMutual,
        body: S.notifyConnectionBody(name),
        route: AppRoutes.chat(connectionId),
      );
    case 'meetup:updated':
      final id = _int(data['id']);
      if (id == null) return null;
      final mine = data['proposedByMe'] == true;
      // Only changes the other person made: they answer my proposals, or
      // propose one to me.
      final body = switch (data['status']) {
        'PROPOSED' when !mine => S.notifyMeetupProposed,
        'ACCEPTED' when mine => S.notifyMeetupAccepted,
        'DECLINED' when mine => S.notifyMeetupDeclined,
        _ => null,
      };
      if (body == null) return null;
      return NotificationAlert(
        topic: NotificationTopic.meetups,
        title: S.meetupTitle,
        body: body,
        route: AppRoutes.meetup(id),
      );
    case 'meetup:checkin':
      final id = _int(data['meetupId']);
      if (id == null) return null;
      return NotificationAlert(
        topic: NotificationTopic.checkins,
        title: S.areYouSafe,
        body: S.notifyCheckinBody,
        route: AppRoutes.checkin(id),
      );
    case 'booking:cancelled':
      final id = _int(data['bookingId']);
      if (id == null) return null;
      return NotificationAlert(
        topic: NotificationTopic.bookings,
        title: S.notifyBookingCancelledTitle,
        body: S.notifyBookingCancelledBody(_int(data['refundedNpr']) ?? 0),
        route: AppRoutes.booking(id),
      );
  }
  return null;
}
