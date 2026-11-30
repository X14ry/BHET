import 'package:flutter/foundation.dart';

import '../../../../core/models/intention.dart';
import '../../../profile/data/models/profile_models.dart';

@immutable
class Icebreaker {
  const Icebreaker({required this.id, required this.text});

  factory Icebreaker.fromJson(Map<String, dynamic> json) =>
      Icebreaker(id: json['id'] as int, text: json['text'] as String);

  final int id;
  final String text;
}

@immutable
class LastMessage {
  const LastMessage({
    required this.id,
    required this.body,
    required this.senderId,
    required this.createdAt,
  });

  factory LastMessage.fromJson(Map<String, dynamic> json) => LastMessage(
    id: json['id'] as int,
    body: json['body'] as String,
    senderId: json['senderId'] as int,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  final int id;
  final String body;
  final int senderId;
  final DateTime createdAt;
}

/// The other person in a connection, as the server shows them to you.
@immutable
class OtherUser {
  const OtherUser({
    required this.userId,
    required this.displayName,
    required this.age,
    required this.intention,
    required this.areaLabel,
    this.photoUrl,
    this.photos = const [],
  });

  factory OtherUser.fromJson(Map<String, dynamic> json) {
    final photos = [
      for (final item in json['photos'] as List? ?? const [])
        Photo.fromJson(item as Map<String, dynamic>),
    ];
    return OtherUser(
      userId: json['userId'] as int,
      displayName: json['displayName'] as String? ?? 'BHET user',
      age: json['age'] as int? ?? 0,
      intention: Intention.fromApi(json['intention']) ?? Intention.friends,
      areaLabel: json['areaLabel'] as String?,
      photoUrl:
          json['photoUrl'] as String? ??
          (photos.isEmpty ? null : photos.first.url),
      photos: photos,
    );
  }

  final int userId;
  final String displayName;
  final int age;
  final Intention intention;
  final String? areaLabel;
  final String? photoUrl;
  final List<Photo> photos;
}

/// A row in the connections list (`GET /connections`).
@immutable
class ConnectionSummary {
  const ConnectionSummary({
    required this.id,
    required this.intention,
    required this.createdAt,
    required this.otherUser,
    required this.lastMessage,
    required this.unreadCount,
  });

  factory ConnectionSummary.fromJson(Map<String, dynamic> json) =>
      ConnectionSummary(
        id: json['id'] as int,
        intention: Intention.fromApi(json['intention']) ?? Intention.friends,
        createdAt: DateTime.parse(json['createdAt'] as String),
        otherUser: OtherUser.fromJson(
          json['otherUser'] as Map<String, dynamic>,
        ),
        lastMessage: json['lastMessage'] == null
            ? null
            : LastMessage.fromJson(json['lastMessage'] as Map<String, dynamic>),
        unreadCount: json['unreadCount'] as int? ?? 0,
      );

  final int id;
  final Intention intention;
  final DateTime createdAt;
  final OtherUser otherUser;
  final LastMessage? lastMessage;
  final int unreadCount;
}

/// One connection with photos, shared interests and icebreakers
/// (`GET /connections/:id`, also returned by a mutual like).
@immutable
class ConnectionDetail {
  const ConnectionDetail({
    required this.id,
    required this.intention,
    required this.otherUser,
    required this.sharedInterests,
    required this.icebreakers,
  });

  factory ConnectionDetail.fromJson(Map<String, dynamic> json) =>
      ConnectionDetail(
        id: json['id'] as int,
        intention: Intention.fromApi(json['intention']) ?? Intention.friends,
        otherUser: OtherUser.fromJson(
          json['otherUser'] as Map<String, dynamic>,
        ),
        sharedInterests: [
          for (final item in json['sharedInterests'] as List? ?? const [])
            Interest.fromJson(item as Map<String, dynamic>),
        ],
        icebreakers: [
          for (final item in json['icebreakers'] as List? ?? const [])
            Icebreaker.fromJson(item as Map<String, dynamic>),
        ],
      );

  final int id;
  final Intention intention;
  final OtherUser otherUser;
  final List<Interest> sharedInterests;
  final List<Icebreaker> icebreakers;
}
