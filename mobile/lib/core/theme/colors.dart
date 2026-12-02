import 'package:flutter/material.dart';

/// Design tokens from the BHET Figma screens (pink + teal on a light mint
/// background). Screens never use these directly: they read the
/// [ColorScheme] built from them in `app_theme.dart`, so dark mode works.
///
/// Colour never carries meaning alone: every status, badge and selection
/// also shows text and an icon.
abstract final class BhetColors {
  // Brand
  /// The Figma pink. Used for large or decorative areas (splash gradient,
  /// logo tile, illustrations), where 3:1 contrast is enough.
  static const pink = Color(0xFFE83880);

  /// The same pink, a little deeper, so white button text and pink text on
  /// the mint background and on white reach WCAG AA (4.5:1). This is the
  /// theme's `primary`.
  static const pinkStrong = Color(0xFFD0286C);

  /// End of the splash gradient (a deeper rose).
  static const pinkDeep = Color(0xFFC2185B);

  /// Tinted backgrounds behind pink content (selected rows, icon circles).
  static const pinkSoft = Color(0xFFFDE7F0);

  /// Secondary actions, success and confirmation, links, map pins.
  static const teal = Color(0xFF087888);
  static const tealSoft = Color(0xFFDDF1F2);

  /// Wallet balance card and other dark teal surfaces.
  static const tealDark = Color(0xFF0B3C44);

  // Surfaces
  static const background = Color(0xFFF0F8F8);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE0E8E8);

  // Text
  static const textPrimary = Color(0xFF101010);

  /// The Figma #707070, one step darker so it stays above 4.5:1 on the
  /// grey fills (search bar, chips) as well as on white.
  static const textSecondary = Color(0xFF6A6A6A);
  static const textDisabled = Color(0xFFC0C0C8);

  // Meaning
  static const danger = Color(0xFFD32F2F);
  static const dangerSoft = Color(0xFFFDECEC);
  static const success = teal;
  static const successSoft = tealSoft;
  static const warning = Color(0xFF8A5A00);
  static const warningSoft = Color(0xFFFFF4D6);

  // Dark theme (derived: lighter brand tints on near-black teal surfaces)
  static const pinkOnDark = Color(0xFFFF84B4);
  static const tealOnDark = Color(0xFF5CC8D4);
  static const backgroundDark = Color(0xFF0E1416);
  static const surfaceDark = Color(0xFF172024);
  static const surfaceDarkHigh = Color(0xFF212C31);
  static const borderDark = Color(0xFF2E3B40);
  static const textPrimaryDark = Color(0xFFECF1F2);
  static const textSecondaryDark = Color(0xFFA6B2B5);
  static const textDisabledDark = Color(0xFF5E6A6E);
  static const dangerOnDark = Color(0xFFFF8A80);

  /// Splash and logo tile background.
  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [pink, pinkDeep],
  );
}

/// Older names kept so existing widgets keep compiling. New code uses
/// [BhetColors] or the theme.
abstract final class AppColors {
  static const seed = BhetColors.pink;

  /// Intention badges (paired with an icon and the words "Friends" / "Dating").
  static const friends = BhetColors.teal;
  static const friendsDark = BhetColors.tealOnDark;
  static const dating = BhetColors.pinkStrong;
  static const datingDark = BhetColors.pinkOnDark;

  /// Behind the logo (splash, About). The native launch screen and the app
  /// icon use the same pink (flutter_native_splash and
  /// flutter_launcher_icons settings in pubspec.yaml).
  static const logoBackground = BhetColors.pink;
  static const logoFriends = Color(0xFF80CBC4);
  static const logoDating = Color(0xFFF8BBD0);
}

/// Status colours for banners and badges, chosen for AA contrast of the
/// `on*` colour against its container in both themes.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.success,
    required this.onSuccess,
    required this.warning,
    required this.onWarning,
    required this.info,
    required this.onInfo,
  });

  final Color success;
  final Color onSuccess;
  final Color warning;
  final Color onWarning;
  final Color info;
  final Color onInfo;

  static const light = StatusColors(
    success: BhetColors.tealSoft,
    onSuccess: Color(0xFF05505B),
    warning: BhetColors.warningSoft,
    onWarning: Color(0xFF5C3B00),
    info: Color(0xFFE3EEF8),
    onInfo: Color(0xFF143A5C),
  );

  static const dark = StatusColors(
    success: Color(0xFF113A40),
    onSuccess: Color(0xFFB4E6EB),
    warning: Color(0xFF3D2E00),
    onWarning: Color(0xFFFFE08A),
    info: Color(0xFF16304A),
    onInfo: Color(0xFFC8DEF4),
  );

  @override
  StatusColors copyWith({
    Color? success,
    Color? onSuccess,
    Color? warning,
    Color? onWarning,
    Color? info,
    Color? onInfo,
  }) {
    return StatusColors(
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      info: info ?? this.info,
      onInfo: onInfo ?? this.onInfo,
    );
  }

  @override
  StatusColors lerp(StatusColors? other, double t) {
    if (other == null) return this;
    return StatusColors(
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      info: Color.lerp(info, other.info, t)!,
      onInfo: Color.lerp(onInfo, other.onInfo, t)!,
    );
  }
}
