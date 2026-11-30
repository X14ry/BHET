import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// One push message (Firebase Cloud Messaging). The server never puts
/// message text, places or times in it; `data` carries the type and ids.
@immutable
class PushMessage {
  const PushMessage({this.title, this.body, this.data = const {}});

  factory PushMessage.fromRemote(RemoteMessage message) => PushMessage(
    title: message.notification?.title,
    body: message.notification?.body,
    data: {
      for (final entry in message.data.entries) entry.key: '${entry.value}',
    },
  );

  final String? title;
  final String? body;
  final Map<String, String> data;
}

/// Push notifications, which are optional. Without Firebase configured
/// [start] returns false and nothing else is used; the app then relies on
/// the live connection and local notifications.
abstract interface class PushService {
  /// Starts Firebase if this build is configured for it. Never throws.
  Future<bool> start();

  bool get isAvailable;

  /// The token the server sends pushes to (null when unavailable).
  Future<String?> token();

  Stream<String> get tokenRefreshes;

  /// Pushes that arrive while the app is open (the system does not show
  /// those, so the app shows them as local notifications).
  Stream<PushMessage> get foregroundMessages;

  /// Pushes the user tapped while the app was in the background.
  Stream<PushMessage> get openedMessages;

  /// The push the user tapped to start the app, if any.
  Future<PushMessage?> launchMessage();
}

/// The real Firebase implementation. Firebase is configured when
/// `android/app/google-services.json` (and for iOS
/// `ios/Runner/GoogleService-Info.plist`) is present at build time; see the
/// README. Without it `Firebase.initializeApp` fails and push stays off.
///
/// Token APIs: firebase_messaging 17 deprecates `getToken`/`onTokenRefresh`
/// in favour of `register()`/`onRegistered`, which return a Firebase
/// Installation ID. The backend's firebase-admin (13.10) sends with
/// `sendEachForMulticast({ tokens })`, which needs FCM registration
/// tokens, so the token APIs are kept on purpose until the server can send
/// to installation IDs.
class FirebasePushService implements PushService {
  bool _available = false;
  Future<bool>? _starting;

  @override
  bool get isAvailable => _available;

  @override
  Future<bool> start() => _starting ??= _start();

  Future<bool> _start() async {
    try {
      await Firebase.initializeApp();
      // Delivery and display permission are separate: the token works
      // either way, and permission is asked from Settings.
      _available = true;
    } on Object catch (error) {
      debugPrint('Push notifications are off (Firebase not configured).');
      if (kDebugMode) debugPrint('$error');
      _available = false;
    }
    return _available;
  }

  @override
  Future<String?> token() async {
    if (!_available) return null;
    try {
      // ignore: deprecated_member_use (see the class comment)
      return await FirebaseMessaging.instance.getToken();
    } on Object {
      // No Google Play services, or no network: try again later.
      return null;
    }
  }

  @override
  Stream<String> get tokenRefreshes => _available
      // ignore: deprecated_member_use (see the class comment)
      ? FirebaseMessaging.instance.onTokenRefresh
      : const Stream.empty();

  @override
  Stream<PushMessage> get foregroundMessages => _available
      ? FirebaseMessaging.onMessage.map(PushMessage.fromRemote)
      : const Stream.empty();

  @override
  Stream<PushMessage> get openedMessages => _available
      ? FirebaseMessaging.onMessageOpenedApp.map(PushMessage.fromRemote)
      : const Stream.empty();

  @override
  Future<PushMessage?> launchMessage() async {
    if (!_available) return null;
    final message = await FirebaseMessaging.instance.getInitialMessage();
    return message == null ? null : PushMessage.fromRemote(message);
  }
}
