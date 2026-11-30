import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/connection_models.dart';

class ConnectionsRepository {
  ConnectionsRepository(this._dio);

  final Dio _dio;

  Future<List<ConnectionSummary>> list() => apiCall(() async {
    final response = await _dio.get<dynamic>('/connections');
    final data = (response.data as Map<String, dynamic>)['data'] as List;
    return [
      for (final item in data)
        ConnectionSummary.fromJson(item as Map<String, dynamic>),
    ];
  });

  Future<ConnectionDetail> detail(int id) => apiCall(() async {
    final response = await _dio.get<dynamic>('/connections/$id');
    return ConnectionDetail.fromJson(
      (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>,
    );
  });
}

final connectionsRepositoryProvider = Provider<ConnectionsRepository>(
  (ref) => ConnectionsRepository(ref.watch(dioProvider)),
);
