import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/realtime_client.dart';
import '../../../core/realtime/realtime_providers.dart';
import '../../../core/router/app_router.dart';
import '../../activities/providers/activities_providers.dart';
import '../../auth/providers/auth_controller.dart';
import '../data/models/notification_alert.dart';
import '../data/models/notification_preferences.dart';
import '../data/repository/push_service.dart';
import 'notification_feed_providers.dart';
import 'notification_providers.dart';

/// Decides when the app shows a notification or the "Are you safe?"
/// prompt, and opens the right screen when one is tapped.
///
/// * App open: live events update the screens, so nothing is shown;
///   a safety check-in opens its prompt. Pushes that arrive while open
///   are shown as local notifications (except for the chat on screen).
/// * App in the background: pushes are shown by the system. Without push
///   (no Firebase), live events still arriving are shown as local
///   notifications.
/// * Every notification respects the switches in Settings.
class NotificationCenter {
  NotificationCenter(this._ref);

  final Ref _ref;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  String? _pending;
  bool _disposed = false;

  NotificationPreferences get _preferences =>
      _ref.read(notificationPreferencesProvider).value ??
      const NotificationPreferences();

  bool get _pushActive =>
      _preferences.push && _ref.read(pushRegistrarProvider.notifier).isActive;

  bool get _foreground => _ref.read(appInForegroundProvider)();

  bool get _ready {
    final auth = _ref.read(authControllerProvider);
    return auth is AuthSignedIn && auth.profileComplete;
  }

  String get _location => _ref
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  Future<void> start() async {
    final local = _ref.read(localNotifierProvider);
    try {
      await local.init(open);
      final payload = await local.launchPayload();
      if (payload != null) open(payload);
    } on Object catch (error) {
      // Notifications are a convenience; the app works without them.
      debugPrint('Local notifications unavailable: $error');
    }
    final push = _ref.read(pushServiceProvider);
    if (!await push.start() || _disposed) return;
    _subscriptions
      ..add(push.foregroundMessages.listen(_onForegroundPush))
      ..add(push.openedMessages.listen(_openPush));
    final launch = await push.launchMessage();
    if (launch != null) _openPush(launch);
  }

  /// Opens [route] now, or as soon as the user is signed in with a
  /// complete profile (a tap can start the app before the session is read).
  void open(String route) {
    if (_disposed) return;
    if (!_ready) {
      _pending = route;
      return;
    }
    _navigate(route);
  }

  void onAuthChanged(AuthState auth) {
    if (auth is AuthSignedOut) {
      _pending = null;
      // Nothing from the previous account stays in the notification shade.
      unawaited(
        _ref.read(localNotifierProvider).cancelAll().catchError((Object _) {}),
      );
      return;
    }
    final route = _pending;
    if (route == null || !_ready) return;
    _pending = null;
    // After the router has applied the sign-in redirect.
    SchedulerBinding.instance.addPostFrameCallback((_) => _navigate(route));
  }

  void _navigate(String route) {
    if (_disposed || _location == route) return;
    final router = _ref.read(routerProvider);
    if (AppRoutes.isInTabs(route)) {
      router.go(route);
    } else {
      router.push(route);
    }
  }

  void _openPush(PushMessage message) {
    final route = routeForPush(message.data);
    if (route != null) open(route);
  }

  void _onForegroundPush(PushMessage message) {
    final topic = topicForPush(message.data['type']);
    final route = routeForPush(message.data);
    if (topic == null || route == null || !_preferences.allows(topic)) return;
    if (topic == NotificationTopic.checkins) {
      open(route); // the in-app prompt instead of a notification
      return;
    }
    if (_location == route) return; // that chat or plan is on screen
    _show(
      NotificationAlert(
        topic: topic,
        title: message.title ?? 'BHET',
        body: message.body ?? '',
        route: route,
      ),
    );
  }

  /// A live (Socket.IO) event for the signed-in user [myId].
  void onRealtimeEvent(RealtimeEvent event, int? myId) {
    final alert = alertForEvent(event, myId);
    if (alert == null || !_preferences.allows(alert.topic)) return;
    if (alert.topic == NotificationTopic.checkins && _foreground) {
      open(alert.route);
      return;
    }
    // The open app shows events itself; with push, the system shows them.
    if (_foreground || _pushActive) return;
    _show(alert);
  }

  void _show(NotificationAlert alert) {
    unawaited(
      _ref
          .read(localNotifierProvider)
          .show(
            id: alert.id,
            topic: alert.topic,
            title: alert.title,
            body: alert.body,
            payload: alert.route,
          )
          .catchError((Object error) {
            debugPrint('Could not show a notification: $error');
          }),
    );
  }

  void dispose() {
    _disposed = true;
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
  }
}

/// Started by the app widget, so taps on notifications work from the
/// first frame.
final notificationCenterProvider = Provider<NotificationCenter>((ref) {
  final center = NotificationCenter(ref);
  ref.listen(authControllerProvider, (_, next) => center.onAuthChanged(next));
  ref.onDispose(center.dispose);
  unawaited(center.start());
  return center;
});

/// Feeds live events to the notification center while the user is signed
/// in with a complete profile, on every screen (watched by the app widget,
/// not the tab shell, which is not mounted on full-screen pages).
final realtimeAlertsProvider = Provider<void>((ref) {
  final ready = ref.watch(
    authControllerProvider.select(
      (a) => a is AuthSignedIn && a.profileComplete,
    ),
  );
  if (!ready) return;
  final client = ref.watch(realtimeClientProvider);
  final myId = ref.watch(sessionUserIdProvider);
  final center = ref.watch(notificationCenterProvider);
  final subscription = client.events.listen((event) {
    center.onRealtimeEvent(event, myId);
    // A moderator cancelled a booking: the bookings, wallet and activity lists change.
    if (event.name == 'booking:cancelled') {
      final id = event.data['bookingId'];
      refreshBookingData(ref, bookingId: id is int ? id : null);
    }
    // Keep the Notifications list and its badges current.
    if (refreshesNotifications(event, myId)) {
      ref.invalidate(notificationFeedProvider);
    }
  });
  ref.onDispose(subscription.cancel);
});
