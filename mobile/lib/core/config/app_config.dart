import 'package:flutter/foundation.dart';

import 'flavor.dart';

/// App-wide configuration.
///
/// The API address comes from, in this order:
///
/// 1. dev flavor only: the address saved on the phone (Change server
///    address, see `server_address_dialog.dart`), so a build made without
///    the address still works after one setting;
/// 2. the address given when building:
///
///      flutter run --dart-define-from-file=config/dev.json
///      flutter run --dart-define=API_BASE_URL=http://192.168.1.10:4000/api/v1
///
///    (`config/dev.json` is your own copy of `config/dev.example.json`;
///    Android Studio's main.dart run configuration passes it too);
/// 3. otherwise `10.0.2.2`, the Android emulator's alias for the host
///    machine (it doesn't work on a real phone).
abstract final class AppConfig {
  /// The address given when building (or the emulator default).
  static const String builtBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: emulatorBaseUrl,
  );

  /// Whether the build was given an address at all.
  static const bool builtWithAddress = bool.hasEnvironment('API_BASE_URL');

  /// Where the saved address is kept (see [KeyValueStore]).
  static const savedAddressKey = 'settings.server_url';

  static String? _savedBaseUrl;

  /// The address saved on the phone, if any.
  static String? get savedBaseUrl => _savedBaseUrl;

  /// Sets (or with null clears) the saved address for this run. Saving it
  /// in the store is the caller's job; the app restarts to use it.
  static void useSavedBaseUrl(String? url) => _savedBaseUrl = url;

  /// The API address this run uses, e.g. `http://192.168.1.10:4000/api/v1`.
  static String get apiBaseUrl => _savedBaseUrl ?? builtBaseUrl;

  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 20);
  static const Duration sendTimeout = Duration(seconds: 20);

  /// `scheme://host:port` of the API, used for Socket.IO and photo URLs.
  static String get serverOrigin {
    final uri = Uri.parse(apiBaseUrl);
    return Uri(scheme: uri.scheme, host: uri.host, port: uri.port).toString();
  }

  /// The default address only works inside the Android emulator.
  static const String emulatorBaseUrl = 'http://10.0.2.2:4000/api/v1';

  /// Whether the "Change server address" option is offered: only in the
  /// dev flavor, and there in debug builds, in builds made without an
  /// address, and once one was saved (so it can be changed back). Staging
  /// and prod builds never offer it ([Flavor]).
  static bool get canChangeServer =>
      kDevTools &&
      canChangeServerIn(
        Flavor.current,
        debug: kDebugMode,
        builtWithAddress: builtWithAddress,
        hasSavedAddress: _savedBaseUrl != null,
      );

  /// [canChangeServer] for any flavor and build (pure, for tests).
  static bool canChangeServerIn(
    Flavor flavor, {
    required bool debug,
    required bool builtWithAddress,
    required bool hasSavedAddress,
  }) => flavor.hasDevTools && (debug || !builtWithAddress || hasSavedAddress);

  /// Turns what someone typed ("192.168.1.10", "192.168.1.10:4000",
  /// "http://192.168.1.10:4000" or a full ".../api/v1" address) into the
  /// API address; null when it isn't a usable address. Port 4000 and http
  /// are assumed when left out.
  static String? normalizeServerAddress(String input) {
    var text = input.trim();
    if (text.isEmpty || RegExp(r'\s').hasMatch(text)) return null;
    if (!text.contains('://')) text = 'http://$text';
    final uri = Uri.tryParse(text);
    if (uri == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        !RegExp(r'^[A-Za-z0-9.-]+$').hasMatch(uri.host)) {
      return null;
    }
    final port = uri.hasPort ? uri.port : 4000;
    return Uri(
      scheme: uri.scheme,
      host: uri.host,
      port: port,
      path: '/api/v1',
    ).toString();
  }

  /// A hint for developers when the server can't be reached: which address
  /// this build uses and how to change it. Null in release builds, so users
  /// never see it.
  static String? unreachableHint({bool debug = kDebugMode}) {
    if (!debug) return null;
    if (apiBaseUrl == emulatorBaseUrl) {
      return 'This build uses $serverOrigin, which only works in the Android '
          'emulator. Tap "Change server address" below and enter your '
          "laptop's address, or run: flutter run "
          '--dart-define-from-file=config/dev.json';
    }
    return 'This build uses $serverOrigin. Check the server is running and '
        'the phone is on the same Wi-Fi.';
  }

  /// A readable reason when API_BASE_URL is not a usable http(s) URL, else null.
  static String? get configurationProblem =>
      configurationProblemFor(apiBaseUrl, Flavor.current);

  /// [configurationProblem] for any address and flavor (pure, for tests).
  /// Staging and prod talk to a public server, so they need HTTPS (their
  /// Android builds refuse plain HTTP anyway).
  static String? configurationProblemFor(String url, Flavor flavor) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.host.isEmpty) {
      return 'API_BASE_URL "$url" is not a valid http(s) address.';
    }
    if (!flavor.isDev && !uri.isScheme('https')) {
      return 'API_BASE_URL "$url" must use https in the ${flavor.name} '
          'build. Build with --dart-define-from-file=config/${flavor.name}.json.';
    }
    return null;
  }
}
