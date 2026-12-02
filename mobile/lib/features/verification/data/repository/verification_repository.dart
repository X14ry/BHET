import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/identity_verification.dart';

/// `/me/verification` (docs/API.md -> Identity verification (demo)).
class VerificationRepository {
  VerificationRepository(this._dio);

  final Dio _dio;

  static IdentityVerification _parse(Response<dynamic> response) =>
      IdentityVerification.fromJson(
        (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>,
      );

  Future<IdentityVerification> get() =>
      apiCall(() async => _parse(await _dio.get<dynamic>('/me/verification')));

  Future<IdentityVerification> completeStep(VerificationStep step) => apiCall(
    () async => _parse(
      await _dio.post<dynamic>('/me/verification/steps/${step.apiValue}'),
    ),
  );

  Future<IdentityVerification> submit() => apiCall(
    () async => _parse(await _dio.post<dynamic>('/me/verification/submit')),
  );
}

final verificationRepositoryProvider = Provider<VerificationRepository>(
  (ref) => VerificationRepository(ref.watch(dioProvider)),
);
