import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/preferences.dart';

class PreferencesRepository {
  PreferencesRepository(this._dio);

  final Dio _dio;

  DiscoveryPreferences _parse(Response<dynamic> response) =>
      DiscoveryPreferences.fromJson(
        (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>,
      );

  Future<DiscoveryPreferences> fetch() =>
      apiCall(() async => _parse(await _dio.get<dynamic>('/me/preferences')));

  Future<DiscoveryPreferences> save(DiscoveryPreferences prefs) => apiCall(
    () async => _parse(
      await _dio.put<dynamic>('/me/preferences', data: prefs.toJson()),
    ),
  );
}

final preferencesRepositoryProvider = Provider<PreferencesRepository>(
  (ref) => PreferencesRepository(ref.watch(dioProvider)),
);
