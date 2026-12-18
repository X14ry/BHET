/// Texts that only developer and tester builds show. They are kept apart
/// from [S] (`core/l10n/app_strings.dart`) because every use is behind a
/// compile-time flavor check (`kPaymentSimulator`, `kDevTools` in
/// `core/config/flavor.dart`), so the prod build contains none of them.
/// Not translated: they are never shown to real users.
abstract final class DevStrings {
  /// Email code screens, when the server runs with NODE_ENV=development.
  static String devOtp(String code) =>
      'Development build: your code is $code (email is simulated).';

  /// eSewa page, test mode, dev and staging builds.
  static const esewaSimulate = 'Simulate payment (test mode)';
  static const esewaSimulateHint =
      'eSewa test login not working? Simulate the payment instead. '
      'Only available in test mode.';
}
