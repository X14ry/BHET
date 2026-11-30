import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/storage/key_value_store.dart';
import '../../auth/providers/auth_controller.dart';
import '../data/models/notification_preferences.dart';
import '../data/repository/device_token_repository.dart';
import '../data/repository/local_notifier.dart';
import '../data/repository/push_service.dart';

/// Platform services, replaced by fakes in tests.
final localNotifierProvider = Provider<LocalNotifier>(
  (ref) => FlutterLocalNotifier(),
);

final pushServiceProvider = Provider<PushService>(
  (ref) => FirebasePushService(),
);

/// Whether BHET is on screen right now (then live events update the
/// screens and no notification is needed).
final appInForegroundProvider = Provider<bool Function()>(
  (ref) => () {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  },
);

/// The notification switches for this phone.
class NotificationPreferencesController
    extends AsyncNotifier<NotificationPreferences> {
  static const storageKey = 'settings.notifications';

  @override
  Future<NotificationPreferences> build() async =>
      NotificationPreferences.decode(
        await ref.read(keyValueStoreProvider).read(storageKey),
      );

  Future<void> save(NotificationPreferences preferences) async {
    state = AsyncData(preferences);
    await ref
        .read(keyValueStoreProvider)
        .write(storageKey, preferences.encode());
  }

  Future<void> setTopic(NotificationTopic topic, bool on) async {
    final current = await future;
    await save(current.withTopic(topic, on));
  }

  Future<void> setPush(bool on) async {
    final current = await future;
    await save(current.withPush(on));
  }
}

final notificationPreferencesProvider =
    AsyncNotifierProvider<
      NotificationPreferencesController,
      NotificationPreferences
    >(NotificationPreferencesController.new);

/// Whether the phone lets BHET show notifications (null: can't tell).
final notificationPermissionProvider = FutureProvider.autoDispose<bool?>((
  ref,
) async {
  try {
    return await ref.watch(localNotifierProvider).isAllowed();
  } on Object {
    return null;
  }
});

/// Whether the user closed the "Turn on notifications?" card on the Plans
/// tab (then only Settings offers it).
class NotificationPromptController extends AsyncNotifier<bool> {
  static const storageKey = 'settings.notification_prompt_dismissed';

  @override
  Future<bool> build() async =>
      await ref.read(keyValueStoreProvider).read(storageKey) == 'true';

  Future<void> dismiss() async {
    state = const AsyncData(true);
    await ref.read(keyValueStoreProvider).write(storageKey, 'true');
  }
}

final notificationPromptDismissedProvider =
    AsyncNotifierProvider<NotificationPromptController, bool>(
      NotificationPromptController.new,
    );

/// Asks for the system permission (after the app explained why) and
/// refreshes what the screens show. Returns whether it was granted.
Future<bool> requestNotificationPermission(WidgetRef ref) async {
  var granted = false;
  try {
    granted = await ref.read(localNotifierProvider).requestPermission();
  } on Object {
    granted = false;
  }
  ref.invalidate(notificationPermissionProvider);
  return granted;
}

/// Whether this build has push notifications (Firebase configured).
final pushAvailableProvider = FutureProvider<bool>(
  (ref) => ref.watch(pushServiceProvider).start(),
);

/// Keeps the server's record of this phone's push token right: registered
/// while signed in with push on, removed when push is switched off and at
/// log-out (so the next person on this phone gets no pushes for the
/// previous account). The state is the token the server has, if known.
class PushRegistrar extends Notifier<String?> {
  @override
  String? build() => null;

  PushService get _push => ref.read(pushServiceProvider);
  DeviceTokenRepository get _repo => ref.read(deviceTokenRepositoryProvider);

  /// Whether pushes reach this phone now.
  bool get isActive => _push.isAvailable && state != null;

  Future<void> sync() async {
    if (!await _push.start()) return;
    final preferences = await ref.read(notificationPreferencesProvider.future);
    if (!ref.mounted || ref.read(sessionUserIdProvider) == null) return;
    if (!preferences.push) {
      await unregister();
      return;
    }
    final token = await _push.token();
    if (token == null || token == state || !ref.mounted) return;
    try {
      await _repo.register(token);
      if (ref.mounted) state = token;
    } on ApiException {
      // Offline or server down: tried again at the next start or refresh.
    }
  }

  /// Best effort; never blocks logging out.
  Future<void> unregister() async {
    if (!_push.isAvailable) return;
    final token = state ?? await _push.token();
    if (ref.mounted) state = null;
    if (token == null) return;
    try {
      await _repo.unregister(token);
    } on ApiException {
      // The server drops tokens that FCM later reports as invalid.
    }
  }

  /// The account was deleted: the server already removed its tokens.
  void forget() => state = null;
}

final pushRegistrarProvider = NotifierProvider<PushRegistrar, String?>(
  PushRegistrar.new,
);

/// Registers the push token while signed in, and again when Firebase
/// rotates it or the push switch changes. Watched by the app widget.
final pushRegistrationProvider = Provider<void>((ref) {
  if (ref.watch(sessionUserIdProvider) == null) return;
  final preferences = ref.watch(notificationPreferencesProvider).value;
  if (preferences == null) return;
  final registrar = ref.read(pushRegistrarProvider.notifier);
  final push = ref.read(pushServiceProvider);
  StreamSubscription<String>? refreshes;
  var disposed = false;
  ref.onDispose(() {
    disposed = true;
    refreshes?.cancel();
  });
  unawaited(() async {
    await registrar.sync();
    if (disposed || !push.isAvailable) return;
    refreshes = push.tokenRefreshes.listen((_) => registrar.sync());
  }());
});
