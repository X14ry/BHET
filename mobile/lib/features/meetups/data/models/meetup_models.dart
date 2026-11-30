import 'package:flutter/foundation.dart';

import '../../../profile/data/models/profile_models.dart';

enum VenueCategory {
  cafe('CAFE', 'Cafe'),
  park('PARK', 'Park'),
  restaurant('RESTAURANT', 'Restaurant'),
  museum('MUSEUM', 'Museum'),
  library('LIBRARY', 'Library'),
  mall('MALL', 'Mall'),
  other('OTHER', 'Other');

  const VenueCategory(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static VenueCategory fromApi(Object? value) =>
      values.firstWhere((c) => c.apiValue == value, orElse: () => other);
}

/// A seeded public venue. There is never a street address or coordinates.
@immutable
class Venue {
  const Venue({
    required this.id,
    required this.name,
    required this.category,
    required this.publicNote,
    required this.area,
  });

  factory Venue.fromJson(Map<String, dynamic> json) => Venue(
    id: json['id'] as int,
    name: json['name'] as String,
    category: VenueCategory.fromApi(json['category']),
    publicNote: json['publicNote'] as String?,
    area: Area.fromJson(json['area'] as Map<String, dynamic>),
  );

  final int id;
  final String name;
  final VenueCategory category;
  final String? publicNote;
  final Area area;
}

enum MeetupStatus {
  proposed('PROPOSED', 'Proposed'),
  accepted('ACCEPTED', 'Accepted'),
  declined('DECLINED', 'Declined'),
  cancelled('CANCELLED', 'Cancelled'),
  completed('COMPLETED', 'Completed');

  const MeetupStatus(this.apiValue, this.label);
  final String apiValue;
  final String label;

  bool get isOpen => this == proposed || this == accepted;

  static MeetupStatus fromApi(Object? value) =>
      values.firstWhere((s) => s.apiValue == value, orElse: () => cancelled);
}

enum MeetupAction {
  accept('ACCEPT'),
  decline('DECLINE'),
  cancel('CANCEL'),
  complete('COMPLETE');

  const MeetupAction(this.apiValue);
  final String apiValue;

  static MeetupAction? fromApi(Object? value) {
    for (final a in values) {
      if (a.apiValue == value) return a;
    }
    return null;
  }
}

/// A meetup plan as the signed-in user sees it. [allowedActions] comes from
/// the server, so the app only shows buttons that will work.
@immutable
class Meetup {
  const Meetup({
    required this.id,
    required this.connectionId,
    required this.proposedByMe,
    required this.venue,
    required this.scheduledAt,
    required this.note,
    required this.status,
    required this.allowedActions,
    this.parentPlanId,
    this.otherName,
  });

  factory Meetup.fromJson(Map<String, dynamic> json) => Meetup(
    id: json['id'] as int,
    connectionId: json['connectionId'] as int,
    proposedByMe: json['proposedByMe'] as bool? ?? false,
    venue: Venue.fromJson(json['venue'] as Map<String, dynamic>),
    scheduledAt: DateTime.parse(json['scheduledAt'] as String),
    note: json['note'] as String?,
    status: MeetupStatus.fromApi(json['status']),
    parentPlanId: json['parentPlanId'] as int?,
    allowedActions: {
      for (final a in json['allowedActions'] as List? ?? const [])
        ?MeetupAction.fromApi(a),
    },
    otherName:
        (json['otherUser'] as Map<String, dynamic>?)?['displayName'] as String?,
  );

  final int id;
  final int connectionId;
  final bool proposedByMe;
  final Venue venue;
  final DateTime scheduledAt;
  final String? note;
  final MeetupStatus status;
  final int? parentPlanId;
  final Set<MeetupAction> allowedActions;

  /// Only in `GET /meetups` (the Plans tab).
  final String? otherName;

  bool can(MeetupAction action) => allowedActions.contains(action);

  /// The other person's open proposal: they can accept, decline or counter.
  bool get awaitingMyAnswer => can(MeetupAction.accept);
}
