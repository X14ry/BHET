import 'package:flutter/foundation.dart';

/// The signed-in account (the server's account object, `/auth/login` `user`).
@immutable
class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.role,
    required this.status,
    required this.emailVerified,
    required this.dateOfBirth,
    required this.age,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
    id: json['id'] as int,
    email: json['email'] as String,
    role: json['role'] as String? ?? 'USER',
    status: json['status'] as String? ?? 'ACTIVE',
    emailVerified: json['emailVerified'] as bool? ?? false,
    dateOfBirth: json['dateOfBirth'] as String? ?? '',
    age: json['age'] as int? ?? 0,
  );

  final int id;
  final String email;
  final String role;
  final String status;
  final bool emailVerified;
  final String dateOfBirth;
  final int age;

  bool get isAdmin => role == 'ADMIN';

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'role': role,
    'status': status,
    'emailVerified': emailVerified,
    'dateOfBirth': dateOfBirth,
    'age': age,
  };

  @override
  bool operator ==(Object other) =>
      other is AuthUser &&
      other.id == id &&
      other.email == email &&
      other.role == role &&
      other.status == status &&
      other.emailVerified == emailVerified &&
      other.dateOfBirth == dateOfBirth &&
      other.age == age;

  @override
  int get hashCode =>
      Object.hash(id, email, role, status, emailVerified, dateOfBirth, age);
}

@immutable
class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
    required this.profileComplete,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String,
    user: AuthUser.fromJson(json['user'] as Map<String, dynamic>),
    profileComplete: json['profileComplete'] as bool? ?? false,
  );

  final String accessToken;
  final String refreshToken;
  final AuthUser user;
  final bool profileComplete;
}

@immutable
class TokenPair {
  const TokenPair({required this.accessToken, required this.refreshToken});

  factory TokenPair.fromJson(Map<String, dynamic> json) => TokenPair(
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String,
  );

  final String accessToken;
  final String refreshToken;
}

/// Result of a request that emails a one-time code. [devOtp] is only present
/// when the server runs with NODE_ENV=development (simulated email).
@immutable
class CodeSent {
  const CodeSent({this.devOtp});

  factory CodeSent.fromJson(Map<String, dynamic> json) =>
      CodeSent(devOtp: json['devOtp'] as String?);

  final String? devOtp;
}

enum OtpPurpose {
  verifyEmail('VERIFY_EMAIL'),
  resetPassword('RESET_PASSWORD');

  const OtpPurpose(this.apiValue);
  final String apiValue;
}
