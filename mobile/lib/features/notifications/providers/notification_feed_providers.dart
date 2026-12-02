import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/realtime/realtime_client.dart';
import '../../auth/providers/auth_controller.dart';
import '../data/models/app_notification.dart';
import '../data/models/notification_alert.dart';
import '../data/repository/notification_feed_repository.dart';

/// The Notifications list. Reloads when a live event adds or reads one
/// (see [refreshesNotifications]); marking read updates it at once.
class NotificationFeedController extends AsyncNotifier<NotificationFeed> {
  NotificationFeedRepository get _repo =>
      ref.read(notificationFeedRepositoryProvider);

  @override
  Future<NotificationFeed> build() {
    // A new account starts with its own list.
    ref.watch(sessionUserIdProvider);
    return _repo.list();
  }

  Future<void> reload() async {
    state = await AsyncValue.guard(_repo.list);
  }

  /// Marks one read (shown at once; put back if the server refuses).
  Future<void> markRead(AppNotification item) async {
    final feed = state.value;
    if (feed == null || item.read) return;
    state = AsyncData(
      NotificationFeed(
        items: [
          for (final n in feed.items) n.id == item.id ? n.markedRead() : n,
        ],
        unreadCount: (feed.unreadCount - 1).clamp(0, feed.unreadCount),
      ),
    );
    try {
      await _repo.markRead(item.id);
    } on ApiException {
      if (ref.mounted) state = AsyncData(feed);
    }
  }

  /// Returns false when the server refused (the list is unchanged).
  Future<bool> markAllRead() async {
    final feed = state.value;
    if (feed == null) return true;
    try {
      await _repo.markAllRead();
    } on ApiException {
      return false;
    }
    if (ref.mounted) {
      state = AsyncData(
        NotificationFeed(
          items: [for (final n in feed.items) n.markedRead()],
          unreadCount: 0,
        ),
      );
    }
    return true;
  }
}

final notificationFeedProvider =
    AsyncNotifierProvider.autoDispose<
      NotificationFeedController,
      NotificationFeed
    >(NotificationFeedController.new);

/// For the bell and Profile badges: 0 until loaded or when it fails.
final unreadNotificationsProvider = Provider.autoDispose<int>(
  (ref) => ref.watch(notificationFeedProvider).value?.unreadCount ?? 0,
);

/// Live events after which the list is out of date: anything that would
/// notify (see [alertForEvent]), a chat being read, or a chat ending.
bool refreshesNotifications(RealtimeEvent event, int? myId) =>
    event.name == 'chat:read' ||
    event.name == 'connection:removed' ||
    alertForEvent(event, myId) != null;
