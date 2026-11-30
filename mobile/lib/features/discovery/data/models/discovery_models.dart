import 'package:flutter/foundation.dart';

import '../../../../core/models/intention.dart';
import '../../../connections/data/models/connection_models.dart';
import '../../../profile/data/models/profile_models.dart';

/// A profile card (`GET /discovery`). Never contains email, date of birth or
/// any coordinates: only an area label and a distance band.
@immutable
class DiscoveryCard {
  const DiscoveryCard({
    required this.userId,
    required this.displayName,
    required this.age,
    required this.intention,
    required this.areaLabel,
    required this.distanceBand,
    required this.photos,
    required this.bio,
    required this.sharedInterests,
    required this.whyShown,
  });

  factory DiscoveryCard.fromJson(Map<String, dynamic> json) => DiscoveryCard(
    userId: json['userId'] as int,
    displayName: json['displayName'] as String,
    age: json['age'] as int,
    intention: Intention.fromApi(json['intention']) ?? Intention.friends,
    areaLabel: json['areaLabel'] as String?,
    distanceBand: json['distanceBand'] as String?,
    photos: [
      for (final item in json['photos'] as List? ?? const [])
        Photo.fromJson(item as Map<String, dynamic>),
    ],
    bio: json['bio'] as String?,
    sharedInterests: [
      for (final item in json['sharedInterests'] as List? ?? const [])
        Interest.fromJson(item as Map<String, dynamic>),
    ],
    whyShown: json['whyShown'] as String? ?? '',
  );

  final int userId;
  final String displayName;
  final int age;
  final Intention intention;
  final String? areaLabel;
  final String? distanceBand;
  final List<Photo> photos;
  final String? bio;
  final List<Interest> sharedInterests;
  final String whyShown;
}

@immutable
class DiscoveryPage {
  const DiscoveryPage({required this.cards, required this.nextCursor});

  final List<DiscoveryCard> cards;
  final String? nextCursor;
}

enum InteractionType {
  like('LIKE'),
  pass('PASS'),
  hide('HIDE');

  const InteractionType(this.apiValue);
  final String apiValue;
}

/// `POST /interactions`: a mutual like comes back with the new connection.
@immutable
class InteractionResult {
  const InteractionResult({required this.matched, this.connection});

  factory InteractionResult.fromJson(Map<String, dynamic> json) =>
      InteractionResult(
        matched: json['matched'] as bool? ?? false,
        connection: json['connection'] == null
            ? null
            : ConnectionDetail.fromJson(
                json['connection'] as Map<String, dynamic>,
              ),
      );

  final bool matched;
  final ConnectionDetail? connection;
}
