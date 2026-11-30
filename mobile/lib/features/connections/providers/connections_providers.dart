import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/realtime_providers.dart';
import '../data/models/connection_models.dart';
import '../data/repository/connections_repository.dart';

/// Active connections, newest activity first. Reloads when a message, read
/// receipt or connection change arrives over the socket.
final connectionsProvider = FutureProvider.autoDispose<List<ConnectionSummary>>(
  (ref) {
    refreshOnEvents(ref, {
      'chat:message',
      'chat:read',
      'connection:new',
      'connection:removed',
    });
    return ref.watch(connectionsRepositoryProvider).list();
  },
);

/// Unread messages across all chats, for the Connections tab badge.
final totalUnreadProvider = Provider.autoDispose<int>((ref) {
  final list = ref.watch(connectionsProvider).value ?? const [];
  return list.fold(0, (sum, c) => sum + c.unreadCount);
});

final connectionDetailProvider = FutureProvider.autoDispose
    .family<ConnectionDetail, int>(
      (ref, id) => ref.watch(connectionsRepositoryProvider).detail(id),
    );
