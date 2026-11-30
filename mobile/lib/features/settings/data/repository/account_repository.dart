import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';

/// `GET /me/export` and `DELETE /me` (docs/API.md -> Your data and account).
class AccountRepository {
  AccountRepository(this._dio);

  final Dio _dio;

  /// Everything the server holds about the user, as JSON.
  Future<Map<String, dynamic>> exportData() => apiCall(() async {
    final response = await _dio.get<dynamic>(
      '/me/export',
      // A big history can take a while on a phone connection.
      options: Options(receiveTimeout: const Duration(minutes: 1)),
    );
    return (response.data as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
  });

  /// Hard delete. Wrong password -> ApiException code `WRONG_PASSWORD`.
  Future<void> deleteAccount(String password) =>
      apiCall(() => _dio.delete<dynamic>('/me', data: {'password': password}));
}

final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepository(ref.watch(dioProvider)),
);
