import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/profile_models.dart';

/// Public catalogs (`/meta/*`): interests, areas, genders.
class CatalogRepository {
  CatalogRepository(this._dio);

  final Dio _dio;

  Future<List<T>> _list<T>(
    String path,
    T Function(Map<String, dynamic>) parse,
  ) {
    return apiCall(() async {
      final response = await _dio.get<dynamic>(path, options: publicRequest());
      final data = (response.data as Map<String, dynamic>)['data'] as List;
      return [for (final item in data) parse(item as Map<String, dynamic>)];
    });
  }

  Future<List<Interest>> interests() =>
      _list('/meta/interests', Interest.fromJson);
  Future<List<Area>> areas() => _list('/meta/areas', Area.fromJson);
  Future<List<GenderOption>> genders() =>
      _list('/meta/genders', GenderOption.fromJson);
}

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => CatalogRepository(ref.watch(dioProvider)),
);

/// Loaded once per app run (the catalogs change only with server seeds).
final interestsCatalogProvider = FutureProvider<List<Interest>>(
  (ref) => ref.watch(catalogRepositoryProvider).interests(),
);
final areasCatalogProvider = FutureProvider<List<Area>>(
  (ref) => ref.watch(catalogRepositoryProvider).areas(),
);
final gendersCatalogProvider = FutureProvider<List<GenderOption>>(
  (ref) => ref.watch(catalogRepositoryProvider).genders(),
);
