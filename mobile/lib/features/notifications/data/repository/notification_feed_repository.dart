import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/app_notification.dart';

/// `/me/notifications` (docs/API.md -> Notifications (in-app list)).
class NotificationFeedRepository {
  NotificationFeedRepository(this._dio);

  final Dio _dio;

  Future<NotificationFeed> list() => apiCall(() async {
    final response = await _dio.get<dynamic>('/me/notifications');
    final json = response.data as Map<String, dynamic>;
    final meta = json['meta'] as Map<String, dynamic>? ?? const {};
    return NotificationFeed(
      items: [
        for (final item in json['data'] as List)
          AppNotification.fromJson(item as Map<String, dynamic>),
      ],
      unreadCount: meta['unreadCount'] as int? ?? 0,
    );
  });

  Future<void> markRead(int id) =>
      apiCall(() => _dio.patch<dynamic>('/me/notifications/$id/read'));

  Future<void> markAllRead() =>
      apiCall(() => _dio.post<dynamic>('/me/notifications/read-all'));
}

final notificationFeedRepositoryProvider = Provider<NotificationFeedRepository>(
  (ref) => NotificationFeedRepository(ref.watch(dioProvider)),
);
