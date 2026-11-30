import 'package:flutter/foundation.dart';

import '../../../../core/models/intention.dart';

@immutable
class Interest {
  const Interest({required this.id, required this.name, this.category});

  factory Interest.fromJson(Map<String, dynamic> json) => Interest(
    id: json['id'] as int,
    name: json['name'] as String,
    category: json['category'] as String?,
  );

  final int id;
  final String name;
  final String? category;

  @override
  bool operator ==(Object other) => other is Interest && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

@immutable
class Area {
  const Area({required this.id, required this.name, required this.city});

  factory Area.fromJson(Map<String, dynamic> json) => Area(
    id: json['id'] as int,
    name: json['name'] as String,
    city: json['city'] as String,
  );

  final int id;
  final String name;
  final String city;

  String get label => '$name, $city';
}

@immutable
class GenderOption {
  const GenderOption({required this.code, required this.label});

  factory GenderOption.fromJson(Map<String, dynamic> json) => GenderOption(
    code: json['code'] as String,
    label: json['label'] as String,
  );

  final String code;
  final String label;
}

@immutable
class Photo {
  const Photo({required this.id, required this.url, required this.position});

  factory Photo.fromJson(Map<String, dynamic> json) => Photo(
    id: json['id'] as int,
    url: json['url'] as String,
    position: json['position'] as int,
  );

  final int id;
  final String url;
  final int position;
}

/// The signed-in user's own profile (`GET /me`).
@immutable
class MyProfile {
  const MyProfile({
    required this.userId,
    required this.email,
    required this.age,
    required this.displayName,
    required this.gender,
    required this.bio,
    required this.intention,
    required this.area,
    required this.showArea,
    required this.interests,
    required this.photos,
    required this.profileComplete,
    required this.missing,
  });

  factory MyProfile.fromJson(Map<String, dynamic> json) {
    final account = json['account'] as Map<String, dynamic>;
    final profile = json['profile'] as Map<String, dynamic>;
    final area = profile['area'] as Map<String, dynamic>?;
    return MyProfile(
      userId: account['id'] as int,
      email: account['email'] as String,
      age: account['age'] as int,
      displayName: profile['displayName'] as String?,
      gender: profile['gender'] as String?,
      bio: profile['bio'] as String?,
      intention: Intention.fromApi(profile['intention']),
      area: area == null ? null : Area.fromJson(area),
      showArea: profile['showArea'] as bool? ?? true,
      interests: [
        for (final item in json['interests'] as List)
          Interest.fromJson(item as Map<String, dynamic>),
      ],
      photos: [
        for (final item in json['photos'] as List)
          Photo.fromJson(item as Map<String, dynamic>),
      ]..sort((a, b) => a.position.compareTo(b.position)),
      profileComplete: json['profileComplete'] as bool? ?? false,
      missing: [
        for (final item in json['missing'] as List? ?? const []) item as String,
      ],
    );
  }

  final int userId;
  final String email;
  final int age;
  final String? displayName;
  final String? gender;
  final String? bio;
  final Intention? intention;
  final Area? area;
  final bool showArea;
  final List<Interest> interests;
  final List<Photo> photos;
  final bool profileComplete;

  /// Server field names still needed, in setup order:
  /// displayName, gender, intention, interests, area.
  final List<String> missing;
}
