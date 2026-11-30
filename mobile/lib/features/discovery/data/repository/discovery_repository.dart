import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/discovery_models.dart';

class DiscoveryRepository {
  DiscoveryRepository(this._dio);

  final Dio _dio;

  Future<DiscoveryPage> fetch({String? cursor, int limit = 10}) =>
      apiCall(() async {
        final response = await _dio.get<dynamic>(
          '/discovery',
          queryParameters: {'limit': limit, 'cursor': ?cursor},
        );
        final body = response.data as Map<String, dynamic>;
        return DiscoveryPage(
          cards: [
            for (final item in body['data'] as List)
              DiscoveryCard.fromJson(item as Map<String, dynamic>),
          ],
          nextCursor:
              (body['meta'] as Map<String, dynamic>?)?['nextCursor'] as String?,
        );
      });

  Future<InteractionResult> interact(int toUserId, InteractionType type) =>
      apiCall(() async {
        final response = await _dio.post<dynamic>(
          '/interactions',
          data: {'toUserId': toUserId, 'type': type.apiValue},
        );
        return InteractionResult.fromJson(
          (response.data as Map<String, dynamic>)['data']
              as Map<String, dynamic>,
        );
      });
}

final discoveryRepositoryProvider = Provider<DiscoveryRepository>(
  (ref) => DiscoveryRepository(ref.watch(dioProvider)),
);
