import '../config/app_config.dart';

/// Photo URLs come from the server (built from its PUBLIC_BASE_URL). If that
/// was left at "localhost", a phone can't load them; point such URLs at the
/// API host the app is already talking to.
String resolveMediaUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme) return url;
  const loopback = {'localhost', '127.0.0.1', '0.0.0.0', '::1'};
  if (!loopback.contains(uri.host)) return url;
  final api = Uri.parse(AppConfig.apiBaseUrl);
  if (loopback.contains(api.host)) {
    return url; // running against a local server on purpose
  }
  return uri
      .replace(scheme: api.scheme, host: api.host, port: api.port)
      .toString();
}
