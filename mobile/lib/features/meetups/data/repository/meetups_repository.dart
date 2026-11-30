import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/meetup_models.dart';

/// Venues and meetup plans (docs/API.md -> Venues, Meetups).
class MeetupsRepository {
  MeetupsRepository(this._dio);

  final Dio _dio;

  Meetup _plan(Response<dynamic> response) => Meetup.fromJson(
    (response.data as Map<String, dynamic>)['data'] as Map<String, dynamic>,
  );

  List<Meetup> _plans(Response<dynamic> response) => [
    for (final item in (response.data as Map<String, dynamic>)['data'] as List)
      Meetup.fromJson(item as Map<String, dynamic>),
  ];

  Future<List<Venue>> venues({int? areaId, VenueCategory? category}) =>
      apiCall(() async {
        final response = await _dio.get<dynamic>(
          '/venues',
          queryParameters: {'areaId': ?areaId, 'category': ?category?.apiValue},
        );
        return [
          for (final item
              in (response.data as Map<String, dynamic>)['data'] as List)
            Venue.fromJson(item as Map<String, dynamic>),
        ];
      });

  /// [scheduledAt] is sent in UTC (the server needs a time zone).
  Future<Meetup> propose({
    required int connectionId,
    required int venueId,
    required DateTime scheduledAt,
    String? note,
    int? replacesPlanId,
  }) => apiCall(() async {
    final trimmed = note?.trim();
    return _plan(
      await _dio.post<dynamic>(
        '/connections/$connectionId/meetups',
        data: {
          'venueId': venueId,
          'scheduledAt': scheduledAt.toUtc().toIso8601String(),
          if (trimmed != null && trimmed.isNotEmpty) 'note': trimmed,
          'replacesPlanId': ?replacesPlanId,
        },
      ),
    );
  });

  Future<List<Meetup>> forConnection(int connectionId) => apiCall(
    () async =>
        _plans(await _dio.get<dynamic>('/connections/$connectionId/meetups')),
  );

  /// The Plans tab: open plans, soonest first.
  Future<List<Meetup>> forMine() => apiCall(
    () async => _plans(
      await _dio.get<dynamic>(
        '/meetups',
        queryParameters: {'status': 'PROPOSED,ACCEPTED'},
      ),
    ),
  );

  Future<Meetup> get(int id) =>
      apiCall(() async => _plan(await _dio.get<dynamic>('/meetups/$id')));

  Future<Meetup> act(int id, MeetupAction action) => apiCall(
    () async => _plan(
      await _dio.patch<dynamic>(
        '/meetups/$id',
        data: {'action': action.apiValue},
      ),
    ),
  );

  /// Plain-text summary for the share sheet (accepted plans only).
  Future<String> shareText(int id) => apiCall(() async {
    final response = await _dio.get<dynamic>('/meetups/$id/share-text');
    final data = response.data;
    return data is String ? data : '$data';
  });
}

final meetupsRepositoryProvider = Provider<MeetupsRepository>(
  (ref) => MeetupsRepository(ref.watch(dioProvider)),
);
