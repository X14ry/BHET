import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/notification_preferences.dart';

/// Notifications shown by the app itself (flutter_local_notifications):
/// for socket events while the app is in the background and for pushes
/// that arrive while it is open. Replaced by a fake in tests.
abstract interface class LocalNotifier {
  /// Creates the channels. [onTap] receives the payload (a route) of a
  /// notification the user tapped while the app was running.
  Future<void> init(void Function(String payload) onTap);

  /// The payload of the notification that started the app, if any.
  Future<String?> launchPayload();

  /// Whether the phone lets BHET show notifications (null: can't tell).
  Future<bool?> isAllowed();

  /// Shows the system permission prompt (Android 13+, iOS). Only called
  /// after the app has explained why.
  Future<bool> requestPermission();

  /// Opens the phone's notification settings for BHET.
  Future<void> openSystemSettings();

  Future<void> show({
    required int id,
    required NotificationTopic topic,
    required String title,
    required String body,
    required String payload,
  });

  Future<void> cancelAll();
}

class FlutterLocalNotifier implements LocalNotifier {
  FlutterLocalNotifier([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// White silhouette (res/drawable/ic_stat_bhet.xml).
  static const _icon = 'ic_stat_bhet';

  /// Channel the system uses for pushes that arrive while the app is
  /// closed (named in AndroidManifest.xml).
  static const pushChannelId = 'updates';

  final FlutterLocalNotificationsPlugin _plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  IOSFlutterLocalNotificationsPlugin? get _ios => _plugin
      .resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin
      >();

  static Importance _importance(NotificationTopic topic) => switch (topic) {
    NotificationTopic.messages || NotificationTopic.checkins => Importance.high,
    _ => Importance.defaultImportance,
  };

  @override
  Future<void> init(void Function(String payload) onTap) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_icon),
        // Permission is asked later, from Settings, after an explanation.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) onTap(payload);
      },
    );
    final android = _android;
    if (android == null) return;
    for (final topic in NotificationTopic.values) {
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          topic.channelId,
          topic.label,
          description: topic.description,
          importance: _importance(topic),
        ),
      );
    }
    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        pushChannelId,
        'Other updates',
        description: 'Push notifications that arrive while BHET is closed',
        importance: Importance.high,
      ),
    );
  }

  @override
  Future<String?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    return details.notificationResponse?.payload;
  }

  @override
  Future<bool?> isAllowed() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return _android?.areNotificationsEnabled();
    }
    return null;
  }

  @override
  Future<bool> requestPermission() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _android?.requestNotificationsPermission() ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return false;
  }

  @override
  Future<void> openSystemSettings() async {
    await _plugin.openAppNotificationSettings();
  }

  @override
  Future<void> show({
    required int id,
    required NotificationTopic topic,
    required String title,
    required String body,
    required String payload,
  }) {
    final important = _importance(topic) == Importance.high;
    return _plugin.show(
      id: id,
      title: title,
      body: body,
      payload: payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          topic.channelId,
          topic.label,
          channelDescription: topic.description,
          icon: _icon,
          importance: _importance(topic),
          priority: important ? Priority.high : Priority.defaultPriority,
          // Lock screens show only "BHET" + the title, never details.
          visibility: NotificationVisibility.private,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  }

  @override
  Future<void> cancelAll() => _plugin.cancelAll();
}
