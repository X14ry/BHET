/// App-wide configuration. The API address is set at build time:
///
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.10:4000/api/v1
///
/// * Real phone on the same Wi-Fi: use the laptop's LAN IP (see README).
/// * Android emulator: the default `10.0.2.2` is the emulator's alias for the
///   host machine.
abstract final class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:4000/api/v1',
  );

  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 20);
  static const Duration sendTimeout = Duration(seconds: 20);

  /// `scheme://host:port` of the API, used for Socket.IO and photo URLs.
  static String get serverOrigin {
    final uri = Uri.parse(apiBaseUrl);
    return Uri(scheme: uri.scheme, host: uri.host, port: uri.port).toString();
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
