import 'dart:async';
import 'dart:typed_data';

import 'package:bhet/core/connectivity/connectivity.dart';
import 'package:bhet/features/notifications/data/models/notification_preferences.dart';
import 'package:bhet/features/notifications/data/repository/local_notifier.dart';
import 'package:bhet/features/notifications/data/repository/push_service.dart';

/// One notification the app showed.
class ShownNotification {
  const ShownNotification(
    this.id,
    this.topic,
    this.title,
    this.body,
    this.payload,
  );

  final int id;
  final NotificationTopic topic;
  final String title;
  final String body;
  final String payload;
}

/// Records notifications instead of showing them; tests can "tap" one.
class FakeLocalNotifier implements LocalNotifier {
  FakeLocalNotifier({this.allowed = true, this.grantOnRequest = true});

  bool? allowed;
  bool grantOnRequest;
  String? launchedWith;
  final List<ShownNotification> shown = [];
  int permissionRequests = 0;
  int settingsOpened = 0;
  int cancelAllCalls = 0;
  void Function(String payload)? _onTap;

  /// Simulates a tap on a notification with [payload].
  void tap(String payload) => _onTap?.call(payload);

  @override
  Future<void> init(void Function(String payload) onTap) async =>
      _onTap = onTap;

  @override
  Future<String?> launchPayload() async => launchedWith;

  @override
  Future<bool?> isAllowed() async => allowed;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    if (grantOnRequest) allowed = true;
    return grantOnRequest;
  }

  @override
  Future<void> openSystemSettings() async => settingsOpened++;

  @override
  Future<void> show({
    required int id,
    required NotificationTopic topic,
    required String title,
    required String body,
    required String payload,
  }) async => shown.add(ShownNotification(id, topic, title, body, payload));

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    shown.clear();
  }
}

/// Firebase stand-in. By default push is not configured, like a build
/// without google-services.json.
class FakePushService implements PushService {
  FakePushService({this.available = false, this.currentToken = 'fcm-token-1'});

  bool available;
  String? currentToken;
  PushMessage? launchedWith;
  final _refreshes = StreamController<String>.broadcast();
  final _foreground = StreamController<PushMessage>.broadcast();
  final _opened = StreamController<PushMessage>.broadcast();

  void refreshToken(String token) {
    currentToken = token;
    _refreshes.add(token);
  }

  /// A push arrives while the app is open.
  void receive(PushMessage message) => _foreground.add(message);

  /// The user taps a push while the app is in the background.
  void open(PushMessage message) => _opened.add(message);

  @override
  Future<bool> start() async => available;

  @override
  bool get isAvailable => available;

  @override
  Future<String?> token() async => available ? currentToken : null;

  @override
  Stream<String> get tokenRefreshes => _refreshes.stream;

  @override
  Stream<PushMessage> get foregroundMessages => _foreground.stream;

  @override
  Stream<PushMessage> get openedMessages => _opened.stream;

  @override
  Future<PushMessage?> launchMessage() async => launchedWith;
}

/// Network state the test controls.
class FakeConnectivity implements ConnectivityMonitor {
  FakeConnectivity({this.online = true});

  bool online;
  final _changes = StreamController<bool>.broadcast();

  void set(bool value) {
    online = value;
    _changes.add(value);
  }

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get changes => _changes.stream;
}

/// One file handed to the share sheet.
class SharedFile {
  const SharedFile(this.bytes, this.fileName, this.mimeType);

  final Uint8List bytes;
  final String fileName;
  final String mimeType;
}

/// All platform fakes for one test (see `pumpApp(platform: ...)`).
class TestPlatform {
  TestPlatform({
    FakeLocalNotifier? notifier,
    FakePushService? push,
    FakeConnectivity? connectivity,
    this.foreground = true,
  }) : notifier = notifier ?? FakeLocalNotifier(),
       push = push ?? FakePushService(),
       connectivity = connectivity ?? FakeConnectivity();

  final FakeLocalNotifier notifier;
  final FakePushService push;
  final FakeConnectivity connectivity;

  /// Whether the app counts as on screen (false: in the background).
  bool foreground;
  final List<SharedFile> sharedFiles = [];
}
