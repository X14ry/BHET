import 'package:flutter/foundation.dart';

/// App-wide configuration. The API address is set at build time:
///
///   flutter run --dart-define-from-file=config/dev.json
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.10:4000/api/v1
///
/// (`config/dev.json` is your own copy of `config/dev.example.json`.)
///
/// * Real phone on the same Wi-Fi: use the laptop's LAN IP (see README).
/// * Android emulator: the default `10.0.2.2` is the emulator's alias for the
///   host machine.
abstract final class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: emulatorBaseUrl,
  );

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

  /// A hint for developers when the server can't be reached: which address
  /// this build uses and how to change it. Null in release builds, so users
  /// never see it.
  static String? unreachableHint({bool debug = kDebugMode}) {
    if (!debug) return null;
    if (apiBaseUrl == emulatorBaseUrl) {
      return 'This build uses $serverOrigin, which only works in the Android '
          'emulator. On a phone, run: flutter run '
          '--dart-define-from-file=config/dev.json';
    }
    return 'This build uses $serverOrigin. Check the server is running and '
        'the phone is on the same Wi-Fi.';
  }

  /// A readable reason when API_BASE_URL is not a usable http(s) URL, else null.
  static String? get configurationProblem {
    final uri = Uri.tryParse(apiBaseUrl);
    if (uri == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.host.isEmpty) {
      return 'API_BASE_URL "$apiBaseUrl" is not a valid http(s) address.';
    }
    return null;
  }
}
