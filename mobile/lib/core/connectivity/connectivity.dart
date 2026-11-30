import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the phone has a network (Wi-Fi, mobile data, ethernet...). It
/// cannot tell whether the BHET server answers: requests still show their
/// own "Can't reach BHET" error with Try again.
abstract interface class ConnectivityMonitor {
  Future<bool> isOnline();
  Stream<bool> get changes;
}

class PlatformConnectivityMonitor implements ConnectivityMonitor {
  final Connectivity _connectivity = Connectivity();

  static bool _online(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  @override
  Future<bool> isOnline() async =>
      _online(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get changes => _connectivity.onConnectivityChanged.map(_online);
}

/// Replaced in tests.
final connectivityMonitorProvider = Provider<ConnectivityMonitor>(
  (ref) => PlatformConnectivityMonitor(),
);

/// True while the phone has a network. If the platform can't say (for
/// example the plugin is missing), the app assumes it is online, so a
/// broken check never hides the screens.
final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final monitor = ref.watch(connectivityMonitorProvider);
  try {
    yield await monitor.isOnline();
  } on Object {
    yield true;
  }
  yield* monitor.changes.distinct().handleError((Object _) {});
});
