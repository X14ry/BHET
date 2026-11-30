import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/dio_client.dart';
import '../models/chat_models.dart';

/// Chat over REST: the history source, and the fallback for sending when the
/// socket is not connected.
class ChatRepository {
  ChatRepository(this._dio);

  final Dio _dio;

  Future<MessagePage> history(
    int connectionId, {
    int? before,
    int limit = 30,
  }) => apiCall(() async {
    final response = await _dio.get<dynamic>(
      '/connections/$connectionId/messages',
      queryParameters: {'limit': limit, 'before': ?before},
    );
    final body = response.data as Map<String, dynamic>;
    return MessagePage(
      messages: [
        for (final item in body['data'] as List)
          ChatMessage.fromJson(item as Map<String, dynamic>),
      ],
      nextBefore:
          (body['meta'] as Map<String, dynamic>?)?['nextBefore'] as int?,
    );
  });

  /// Safe to repeat with the same [clientId]: the server stores it once.
  Future<ChatMessage> send(int connectionId, String body, String clientId) =>
      apiCall(() async {
        final response = await _dio.post<dynamic>(
          '/connections/$connectionId/messages',
          data: {'body': body, 'clientId': clientId},
        );
        return ChatMessage.fromJson(
          (response.data as Map<String, dynamic>)['data']
              as Map<String, dynamic>,
        );
      });

  Future<void> markRead(int connectionId, {int? upToMessageId}) => apiCall(
    () => _dio.post<dynamic>(
      '/connections/$connectionId/read',
      data: {'upToMessageId': ?upToMessageId},
    ),
  );
}

final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(ref.watch(dioProvider)),
);
