import 'package:flutter/material.dart';

/// Brand and meaning colours. Colour never carries meaning alone: every
/// status and intention badge also shows text and an icon.
abstract final class AppColors {
  /// Seed for the Material 3 colour scheme (a calm indigo).
  static const seed = Color(0xFF3F51B5);

  /// Intention badges (paired with an icon and the words "Friends" / "Dating").
  static const friends = Color(0xFF00796B);
  static const friendsDark = Color(0xFF4DB6AC);
  static const dating = Color(0xFFC2185B);
  static const datingDark = Color(0xFFF48FB1);

  /// Logo and splash: two rings on the seed indigo (the same values are in
  /// android/app/src/main/res/values/colors.xml and tool/generate_icons.dart).
  static const logoBackground = seed;
  static const logoFriends = Color(0xFF80CBC4);
  static const logoDating = Color(0xFFF8BBD0);
}

/// Status colours for banners, chosen for AA contrast against their
/// container colour in both light and dark themes.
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
    success: Color(0xFFDCEFDF),
    onSuccess: Color(0xFF14532D),
    warning: Color(0xFFFFF0C7),
    onWarning: Color(0xFF5C3B00),
    info: Color(0xFFDDE6FF),
    onInfo: Color(0xFF1A2E6B),
  );

  static const dark = StatusColors(
    success: Color(0xFF1E3B26),
    onSuccess: Color(0xFFB7E4C2),
    warning: Color(0xFF3D2E00),
    onWarning: Color(0xFFFFE08A),
    info: Color(0xFF1C2A52),
    onInfo: Color(0xFFC9D6FF),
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
