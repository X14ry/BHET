import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/trusted_contact.dart';

/// `/me/trusted-contacts` (docs/API.md -> Trusted contacts).
class TrustedContactsRepository {
  TrustedContactsRepository(this._dio);

  final Dio _dio;

  Future<List<TrustedContact>> list() => apiCall(() async {
    final response = await _dio.get<dynamic>('/me/trusted-contacts');
    return [
      for (final item
          in (response.data as Map<String, dynamic>)['data'] as List)
        TrustedContact.fromJson(item as Map<String, dynamic>),
    ];
  });

  /// At least one of [phone] and [email]; the server normalises both.
  Future<TrustedContact> add({
    required String name,
    String? phone,
    String? email,
  }) => apiCall(() async {
    String? clean(String? value) {
      final trimmed = value?.trim();
      return trimmed == null || trimmed.isEmpty ? null : trimmed;
    }

    final response = await _dio.post<dynamic>(
      '/me/trusted-contacts',
      data: {
        'name': name.trim(),
        'phone': ?clean(phone),
        'email': ?clean(email),
      },
    );
    return TrustedContact.fromJson(
      (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>,
    );
  });

  Future<void> remove(int id) =>
      apiCall(() => _dio.delete<dynamic>('/me/trusted-contacts/$id'));
}

final trustedContactsRepositoryProvider = Provider<TrustedContactsRepository>(
  (ref) => TrustedContactsRepository(ref.watch(dioProvider)),
);
