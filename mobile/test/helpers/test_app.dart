import 'dart:typed_data';

import 'package:bhet/app.dart';
import 'package:bhet/core/network/dio_client.dart';
import 'package:bhet/core/realtime/realtime_providers.dart';
import 'package:bhet/core/router/app_router.dart';
import 'package:bhet/core/connectivity/connectivity.dart';
import 'package:bhet/core/storage/key_value_store.dart';
import 'package:bhet/core/utils/sharing.dart';
import 'package:bhet/core/widgets/network_photo.dart';
import 'package:bhet/core/widgets/server_address_dialog.dart';
import 'package:bhet/features/activities/data/repository/esewa_launcher.dart';
import 'package:bhet/features/activities/presentation/widgets/activity_widgets.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:bhet/features/notifications/providers/notification_providers.dart';
import 'package:bhet/features/profile/data/repository/photo_picker.dart';
import 'package:bhet/features/settings/presentation/screens/admin_panel_screen.dart';
import 'package:bhet/features/profile/data/repository/profile_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'fake_api.dart';
import 'fake_esewa.dart';
import 'fake_platform.dart';
import 'fake_realtime.dart';

/// Overrides that replace the network, secure storage, the photo picker,
/// the share sheet, notifications, push and connectivity.
List<Override> testOverrides(
  FakeApi api,
  MemoryKeyValueStore store, [
  PhotoPicker? photoPicker,
  TextSharer? sharer,
  TestPlatform? platform,
  PhotoBuilder? photoBuilder,
  ServerCheck? serverCheck,
]) {
  final fakes = platform ?? TestPlatform();
  return [
    httpClientAdapterProvider.overrideWithValue(api),
    // Never a real socket in tests: the backend's fake, or an idle one.
    realtimeFactoryProvider.overrideWithValue(
      (ref) => api.realtime ?? FakeRealtime(),
    ),
    textSharerProvider.overrideWithValue(sharer ?? (text, {origin}) async {}),
    keyValueStoreProvider.overrideWithValue(store),
    photoPickerProvider.overrideWithValue(photoPicker ?? FakePhotoPicker()),
    // The real image cache needs platform plugins; tests see a keyed box.
    photoBuilderProvider.overrideWithValue(
      photoBuilder ??
          (context, url, fit) =>
              ColoredBox(key: ValueKey('photo:$url'), color: Colors.grey),
    ),
    fileSharerProvider.overrideWithValue(
      (bytes, {required fileName, required mimeType, origin}) async =>
          fakes.sharedFiles.add(SharedFile(bytes, fileName, mimeType)),
    ),
    localNotifierProvider.overrideWithValue(fakes.notifier),
    pushServiceProvider.overrideWithValue(fakes.push),
    connectivityMonitorProvider.overrideWithValue(fakes.connectivity),
    appInForegroundProvider.overrideWithValue(() => fakes.foreground),
    // No WebView and no map tiles in tests.
    esewaLauncherProvider.overrideWithValue(api.esewa ?? FakeEsewaLauncher()),
    // "Change server address" never reaches a real network in tests.
    serverCheckProvider.overrideWithValue(serverCheck ?? (_) async => true),
    adminPanelViewProvider.overrideWithValue(
      (context, url) => Center(
        key: const ValueKey('admin-panel-view'),
        child: Text(url.toString()),
      ),
    ),
    venueMapBuilderProvider.overrideWithValue(
      (context, venue) =>
          ColoredBox(key: ValueKey('map:${venue.id}'), color: Colors.green),
    ),
  ];
}

/// Hands out a tiny "photo" instead of opening the gallery or camera.
class FakePhotoPicker implements PhotoPicker {
  FakePhotoPicker({this.cancel = false, this.size = 64});

  /// Behaves as if the user closed the picker.
  bool cancel;

  /// Bytes in the picked file.
  int size;
  final List<PhotoSource> picked = [];

  @override
  Future<PickedPhoto?> pick(PhotoSource source) async {
    picked.add(source);
    if (cancel) return null;
    return PickedPhoto(
      bytes: Uint8List(size),
      filename: 'photo${picked.length}.jpg',
    );
  }
}

ProviderContainer testContainer(
  FakeApi api, [
  MemoryKeyValueStore? store,
  TestPlatform? platform,
]) {
  final container = ProviderContainer(
    overrides: testOverrides(
      api,
      store ?? MemoryKeyValueStore(),
      null,
      null,
      platform,
    ),
    retry: (retryCount, error) => null,
  );
  addTearDown(container.dispose);
  return container;
}

/// Waits until the saved session has been read.
Future<AuthState> settledAuth(ProviderContainer container) async {
  for (var i = 0; i < 50; i++) {
    final state = container.read(authControllerProvider);
    if (state is! AuthRestoring) return state;
    await Future<void>.delayed(Duration.zero);
  }
  throw StateError('auth never settled');
}

/// The whole app with fakes, optionally starting with saved values.
Future<void> pumpApp(
  WidgetTester tester, {
  required FakeApi api,
  MemoryKeyValueStore? store,
  PhotoPicker? photoPicker,
  TextSharer? sharer,
  TestPlatform? platform,
  double textScale = 1.0,
  ServerCheck? serverCheck,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: testOverrides(
        api,
        store ?? MemoryKeyValueStore(),
        photoPicker,
        sharer,
        platform,
        null,
        serverCheck,
      ),
      retry: (retryCount, error) => null,
      child: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: const BhetApp(),
      ),
    ),
  );
  await tester.pump();
}

/// Navigates the running app (through its real router and redirect rules).
Future<void> goTo(WidgetTester tester, String location) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(BhetApp)),
  );
  container.read(routerProvider).go(location);
  await tester.pumpAndSettle();
}

/// Pumps frames until [finder] matches (pumpAndSettle can't be used while
/// a progress indicator is animating).
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxFrames = 100,
}) async {
  for (var i = 0; i < maxFrames; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 50));
  }
  throw TestFailure('Not found after $maxFrames frames: $finder');
}

/// Values a returning, signed-in user has in secure storage.
Map<String, String> signedInValues({
  bool onboardingSeen = true,
  bool profileComplete = false,
}) => {
  'auth.access_token': 'access-1',
  'auth.refresh_token': 'refresh-1',
  'auth.user':
      '{"id":1,"email":"asha@example.test","role":"USER","status":"ACTIVE","emailVerified":true,'
      '"dateOfBirth":"2000-05-17","age":26,"profileComplete":$profileComplete}',
  if (onboardingSeen) 'onboarding.seen': 'true',
};
