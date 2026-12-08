import 'dart:convert';

import 'package:flutter/foundation.dart';

/// What a notification is about. Each topic has its own switch in
/// Settings and its own Android channel (so it can also be muted in the
/// phone's settings).
enum NotificationTopic {
  messages('messages', 'Messages', 'New chat messages (never the text)'),
  connections('connections', 'New connections', 'When a like is mutual'),
  meetups('meetups', 'Meetup plans', 'Proposals and answers to your plans'),
  checkins(
    'checkins',
    'Safety check-ins',
    '"Are you safe?" after a meetup has started',
  ),
  bookings(
    'bookings',
    'Bookings',
    'When BHET cancels a session you booked (with your refund)',
  );

  const NotificationTopic(this.channelId, this.label, this.description);

  final String channelId;
  final String label;
  final String description;
}

/// Notification choices for this phone (not synced to the account).
@immutable
class NotificationPreferences {
  const NotificationPreferences({
    this.push = true,
    this.messages = true,
    this.connections = true,
    this.meetups = true,
    this.checkins = true,
    this.bookings = true,
  });

  factory NotificationPreferences.decode(String? raw) {
    if (raw == null) return const NotificationPreferences();
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      bool flag(String key) => json[key] is bool ? json[key] as bool : true;
      return NotificationPreferences(
        push: flag('push'),
        messages: flag('messages'),
        connections: flag('connections'),
        meetups: flag('meetups'),
        checkins: flag('checkins'),
        bookings: flag('bookings'),
      );
    } on FormatException {
      return const NotificationPreferences();
    } on TypeError {
      return const NotificationPreferences();
    }
  }

  /// Push notifications through Firebase (when this build has it). Off
  /// removes this phone from the server, so nothing is pushed at all.
  final bool push;
  final bool messages;
  final bool connections;
  final bool meetups;
  final bool checkins;
  final bool bookings;

  bool allows(NotificationTopic topic) => switch (topic) {
    NotificationTopic.messages => messages,
    NotificationTopic.connections => connections,
    NotificationTopic.meetups => meetups,
    NotificationTopic.checkins => checkins,
    NotificationTopic.bookings => bookings,
  };

  NotificationPreferences withTopic(NotificationTopic topic, bool on) =>
      NotificationPreferences(
        push: push,
        messages: topic == NotificationTopic.messages ? on : messages,
        connections: topic == NotificationTopic.connections ? on : connections,
        meetups: topic == NotificationTopic.meetups ? on : meetups,
        checkins: topic == NotificationTopic.checkins ? on : checkins,
        bookings: topic == NotificationTopic.bookings ? on : bookings,
      );

  NotificationPreferences withPush(bool on) => NotificationPreferences(
    push: on,
    messages: messages,
    connections: connections,
    meetups: meetups,
    checkins: checkins,
    bookings: bookings,
  );

  String encode() => jsonEncode({
    'push': push,
    'messages': messages,
    'connections': connections,
    'meetups': meetups,
    'checkins': checkins,
    'bookings': bookings,
  });

  @override
  bool operator ==(Object other) =>
      other is NotificationPreferences && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
}
