import 'package:flutter/foundation.dart';

/// Where a (demo) identity verification is.
enum VerificationStatus {
  notStarted('NOT_STARTED'),
  pending('PENDING'),
  verified('VERIFIED'),
  rejected('REJECTED');

  const VerificationStatus(this.apiValue);

  final String apiValue;

  static VerificationStatus fromApi(Object? value) => values.firstWhere(
    (s) => s.apiValue == value,
    orElse: () => VerificationStatus.notStarted,
  );

  /// Steps can be done (again) and submitted.
  bool get isEditable => this == notStarted || this == rejected;
}

/// The two steps, with their path in `POST /me/verification/steps/:step`.
enum VerificationStep {
  selfie('selfie'),
  idDocument('id-document');

  const VerificationStep(this.apiValue);

  final String apiValue;
}

/// `GET /me/verification`. Demo only: no image or document is taken,
/// uploaded or stored (docs/API.md -> Identity verification).
@immutable
class IdentityVerification {
  const IdentityVerification({
    required this.status,
    this.selfieDoneAt,
    this.idDocumentDoneAt,
    this.submittedAt,
    this.reviewedAt,
  });

  factory IdentityVerification.fromJson(Map<String, dynamic> json) {
    DateTime? at(String key) {
      final value = json[key];
      return value is String ? DateTime.parse(value) : null;
    }

    return IdentityVerification(
      status: VerificationStatus.fromApi(json['status']),
      selfieDoneAt: at('selfieDoneAt'),
      idDocumentDoneAt: at('idDocumentDoneAt'),
      submittedAt: at('submittedAt'),
      reviewedAt: at('reviewedAt'),
    );
  }

  final VerificationStatus status;
  final DateTime? selfieDoneAt;
  final DateTime? idDocumentDoneAt;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;

  bool isDone(VerificationStep step) => switch (step) {
    VerificationStep.selfie => selfieDoneAt != null,
    VerificationStep.idDocument => idDocumentDoneAt != null,
  };

  bool get canSubmit =>
      status.isEditable && VerificationStep.values.every(isDone);
}
