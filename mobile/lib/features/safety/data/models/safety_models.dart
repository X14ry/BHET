import 'package:flutter/foundation.dart';

@immutable
class ReportReason {
  const ReportReason({required this.code, required this.label});

  factory ReportReason.fromJson(Map<String, dynamic> json) => ReportReason(
    code: json['code'] as String,
    label: json['label'] as String,
  );

  final String code;
  final String label;
}

@immutable
class BlockedUser {
  const BlockedUser({
    required this.userId,
    required this.displayName,
    required this.blockedAt,
  });

  factory BlockedUser.fromJson(Map<String, dynamic> json) => BlockedUser(
    userId: json['userId'] as int,
    displayName: json['displayName'] as String? ?? 'BHET user',
    blockedAt: DateTime.parse(json['blockedAt'] as String),
  );

  final int userId;
  final String displayName;
  final DateTime blockedAt;
}

/// Who a safety action is about, and where it was opened from.
@immutable
class SafetyTarget {
  const SafetyTarget({
    required this.userId,
    required this.displayName,
    this.connectionId,
  });

  final int userId;
  final String displayName;

  /// Set when opened from a chat or connection (enables Unmatch; reports
  /// are linked to it).
  final int? connectionId;
}
