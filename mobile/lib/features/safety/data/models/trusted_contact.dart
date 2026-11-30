import 'package:flutter/foundation.dart';

/// Someone the user may send a meetup plan to. BHET never contacts them.
@immutable
class TrustedContact {
  const TrustedContact({
    required this.id,
    required this.name,
    this.phone,
    this.email,
  });

  factory TrustedContact.fromJson(Map<String, dynamic> json) => TrustedContact(
    id: json['id'] as int,
    name: json['name'] as String,
    phone: json['phone'] as String?,
    email: json['email'] as String?,
  );

  /// The server allows this many per user (409 TRUSTED_CONTACT_LIMIT).
  static const maxCount = 3;

  final int id;
  final String name;
  final String? phone;
  final String? email;

  /// How to reach them: phone and/or email.
  String get reach =>
      [?phone, ?email].where((value) => value.isNotEmpty).join(' · ');
}
