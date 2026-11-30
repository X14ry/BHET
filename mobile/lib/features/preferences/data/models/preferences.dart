import 'package:flutter/foundation.dart';

/// FRIENDS, DATING or ANY (shown as Friends / Dating / Both).
enum IntentionFilter {
  friends('FRIENDS', 'Friends'),
  dating('DATING', 'Dating'),
  any('ANY', 'Both');

  const IntentionFilter(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static IntentionFilter fromApi(Object? value) => values.firstWhere(
    (f) => f.apiValue == value,
    orElse: () => IntentionFilter.any,
  );
}

/// Discovery preferences (`GET/PUT /me/preferences`).
@immutable
class DiscoveryPreferences {
  const DiscoveryPreferences({
    required this.intentionFilter,
    required this.ageMin,
    required this.ageMax,
    required this.maxDistanceKm,
    required this.showGender,
    this.isDefault = false,
  });

  factory DiscoveryPreferences.fromJson(Map<String, dynamic> json) =>
      DiscoveryPreferences(
        intentionFilter: IntentionFilter.fromApi(json['intentionFilter']),
        ageMin: json['ageMin'] as int,
        ageMax: json['ageMax'] as int,
        maxDistanceKm: json['maxDistanceKm'] as int?,
        showGender: (json['showGender'] as List?)?.cast<String>(),
        isDefault: json['isDefault'] as bool? ?? false,
      );

  static const ageLimitMin = 18;
  static const ageLimitMax = 99;

  /// The server's allowed bands; null = anywhere.
  static const distanceBands = <int?>[5, 10, 25, 50, null];

  final IntentionFilter intentionFilter;
  final int ageMin;
  final int ageMax;
  final int? maxDistanceKm;

  /// Gender codes to show; null = everyone.
  final List<String>? showGender;

  /// True until the user saves preferences for the first time.
  final bool isDefault;

  DiscoveryPreferences copyWith({
    IntentionFilter? intentionFilter,
    int? ageMin,
    int? ageMax,
    int? Function()? maxDistanceKm,
    List<String>? Function()? showGender,
  }) {
    return DiscoveryPreferences(
      intentionFilter: intentionFilter ?? this.intentionFilter,
      ageMin: ageMin ?? this.ageMin,
      ageMax: ageMax ?? this.ageMax,
      maxDistanceKm: maxDistanceKm != null
          ? maxDistanceKm()
          : this.maxDistanceKm,
      showGender: showGender != null ? showGender() : this.showGender,
      isDefault: isDefault,
    );
  }

  Map<String, dynamic> toJson() => {
    'intentionFilter': intentionFilter.apiValue,
    'ageMin': ageMin,
    'ageMax': ageMax,
    'maxDistanceKm': maxDistanceKm,
    'showGender': showGender,
  };
}

String distanceLabel(int? km) => km == null ? 'Anywhere' : 'Within $km km';
