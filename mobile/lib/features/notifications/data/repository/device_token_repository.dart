import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';

/// `POST/DELETE /me/device-token` (docs/API.md -> Me, Push notifications).
class DeviceTokenRepository {
  DeviceTokenRepository(this._dio);

  final Dio _dio;

  static String get platform => switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'IOS',
    _ => 'ANDROID',
  };

  Future<void> register(String fcmToken) => apiCall(
    () => _dio.post<dynamic>(
      '/me/device-token',
      data: {'fcmToken': fcmToken, 'platform': platform},
    ),
  );

  Future<void> unregister(String fcmToken) => apiCall(
    () =>
        _dio.delete<dynamic>('/me/device-token', data: {'fcmToken': fcmToken}),
  );
}

final deviceTokenRepositoryProvider = Provider<DeviceTokenRepository>(
  (ref) => DeviceTokenRepository(ref.watch(dioProvider)),
);
