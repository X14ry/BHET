import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

/// The build flavor: which environment this app talks to and which
/// developer-only features it contains.
///
/// | Flavor    | Android id              | Name      | API                     |
/// | --------- | ----------------------- | --------- | ----------------------- |
/// | `dev`     | `com.bhet.bhet.dev`     | BHET Dev  | your laptop (HTTP, LAN) |
/// | `staging` | `com.bhet.bhet.staging` | BHET Beta | public staging (HTTPS)  |
/// | `prod`    | `com.bhet.bhet`         | BHET      | production (HTTPS)      |
///
/// Build with the matching flavor and config file, for example:
///
///     flutter run --flavor dev --dart-define-from-file=config/dev.json
///     flutter build apk --flavor staging --dart-define-from-file=config/staging.json
///
/// The flavor comes from `--flavor` itself (Flutter's [appFlavor]), so it
/// can't disagree with the Android build. Without one (`flutter test`, or an
/// iOS build, which has no flavors yet) debug and profile builds count as
/// `dev`, and release builds as `prod`, the safe choice.
enum Flavor {
  dev,
  staging,
  prod;

  /// The flavor of this build, a compile-time constant. To have guarded
  /// code removed from other flavors, test the `k...` constants below
  /// (`if (kPaymentSimulator)`), which the compiler can fold.
  static const Flavor current = _flavorName == 'prod'
      ? Flavor.prod
      : _flavorName == 'staging'
      ? Flavor.staging
      : Flavor.dev;

  static const String _flavorName =
      appFlavor ?? (kReleaseMode ? 'prod' : 'dev');

  bool get isDev => this == Flavor.dev;
  bool get isProd => this == Flavor.prod;

  /// "Simulate payment (test mode)" on the eSewa page: dev and staging only
  /// (staging testers can't always log in to eSewa's sandbox). The prod
  /// build doesn't contain it, and a production server refuses it.
  bool get hasPaymentSimulator => this != Flavor.prod;

  /// Developer helpers: "Change server address", the development code hint
  /// on the email code screen. Dev builds only.
  bool get hasDevTools => this == Flavor.dev;
}

/// Compile-time copies of the [Flavor.current] checks. Use these in `if`s so
/// the compiler drops the guarded code (and its strings) from other flavors.
const bool kPaymentSimulator = Flavor.current != Flavor.prod;
const bool kDevTools = Flavor.current == Flavor.dev;
