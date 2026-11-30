import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/safety_models.dart';

/// Block, report, unmatch (docs/API.md -> Safety, Connections).
class SafetyRepository {
  SafetyRepository(this._dio);

  final Dio _dio;

  Future<List<ReportReason>> reportReasons() => apiCall(() async {
    final response = await _dio.get<dynamic>(
      '/meta/report-reasons',
      options: publicRequest(),
    );
    return [
      for (final item
          in (response.data as Map<String, dynamic>)['data'] as List)
        ReportReason.fromJson(item as Map<String, dynamic>),
    ];
  });

  Future<void> block(int userId) => apiCall(
    () => _dio.post<dynamic>('/safety/block', data: {'userId': userId}),
  );

  Future<void> unblock(int userId) =>
      apiCall(() => _dio.delete<dynamic>('/safety/block/$userId'));

  Future<List<BlockedUser>> blocks() => apiCall(() async {
    final response = await _dio.get<dynamic>('/safety/blocks');
    return [
      for (final item
          in (response.data as Map<String, dynamic>)['data'] as List)
        BlockedUser.fromJson(item as Map<String, dynamic>),
    ];
  });

  /// Returns whether the person is now blocked too.
  Future<bool> report({
    required int userId,
    required String reason,
    String? details,
    int? connectionId,
    bool alsoBlock = false,
  }) => apiCall(() async {
    final trimmed = details?.trim();
    final response = await _dio.post<dynamic>(
      '/safety/report',
      data: {
        'userId': userId,
        'reason': reason,
        if (trimmed != null && trimmed.isNotEmpty) 'details': trimmed,
        'connectionId': ?connectionId,
        if (alsoBlock) 'alsoBlock': true,
      },
    );
    final data =
        (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    return data['blocked'] == true;
  });

  Future<void> unmatch(int connectionId) =>
      apiCall(() => _dio.delete<dynamic>('/connections/$connectionId'));
}

final safetyRepositoryProvider = Provider<SafetyRepository>(
  (ref) => SafetyRepository(ref.watch(dioProvider)),
);
