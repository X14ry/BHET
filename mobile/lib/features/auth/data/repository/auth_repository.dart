import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/auth_models.dart';

/// `/auth/*` endpoints (docs/API.md → Auth). Throws [ApiException].
class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  Map<String, dynamic> _data(Response<dynamic> response) =>
      (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;

  Future<CodeSent> register({
    required String email,
    required String password,
    required String dateOfBirth,
  }) {
    return apiCall(() async {
      final response = await _dio.post<dynamic>(
        '/auth/register',
        data: {
          'email': email.trim(),
          'password': password,
          'dateOfBirth': dateOfBirth,
        },
        options: publicRequest(),
      );
      return CodeSent.fromJson(_data(response));
    });
  }

  Future<void> verifyEmail({required String email, required String code}) {
    return apiCall(() async {
      await _dio.post<dynamic>(
        '/auth/verify-email',
        data: {'email': email.trim(), 'otp': code.trim()},
        options: publicRequest(),
      );
    });
  }

  Future<CodeSent> resendCode({
    required String email,
    required OtpPurpose purpose,
  }) {
    return apiCall(() async {
      final response = await _dio.post<dynamic>(
        '/auth/resend-otp',
        data: {'email': email.trim(), 'purpose': purpose.apiValue},
        options: publicRequest(),
      );
      return CodeSent.fromJson(_data(response));
    });
  }

  Future<AuthSession> login({required String email, required String password}) {
    return apiCall(() async {
      final response = await _dio.post<dynamic>(
        '/auth/login',
        data: {'email': email.trim(), 'password': password},
        options: publicRequest(),
      );
      return AuthSession.fromJson(_data(response));
    });
  }

  /// Best effort: revokes the refresh token on the server.
  Future<void> logout(String refreshToken) {
    return apiCall(() async {
      await _dio.post<dynamic>(
        '/auth/logout',
        data: {'refreshToken': refreshToken},
        options: publicRequest(),
      );
    });
  }

  Future<CodeSent> forgotPassword(String email) {
    return apiCall(() async {
      final response = await _dio.post<dynamic>(
        '/auth/forgot-password',
        data: {'email': email.trim()},
        options: publicRequest(),
      );
      return CodeSent.fromJson(_data(response));
    });
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return apiCall(() async {
      await _dio.post<dynamic>(
        '/auth/reset-password',
        data: {
          'email': email.trim(),
          'otp': code.trim(),
          'newPassword': newPassword,
        },
        options: publicRequest(),
      );
    });
  }

  /// Signed in. Returns a new token pair for this device (others are signed out).
  Future<TokenPair> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    return apiCall(() async {
      final response = await _dio.post<dynamic>(
        '/auth/change-password',
        data: {'currentPassword': currentPassword, 'newPassword': newPassword},
      );
      return TokenPair.fromJson(_data(response));
    });
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(dioProvider)),
);
