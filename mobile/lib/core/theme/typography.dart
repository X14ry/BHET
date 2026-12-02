import 'package:flutter/material.dart';

/// Plus Jakarta Sans, bundled in `assets/fonts` (SIL Open Font License),
/// so text looks the same offline and nothing is downloaded at run time.
const bhetFontFamily = 'PlusJakartaSans';

/// The design's type scale mapped onto Material roles, so stock widgets
/// (app bars, list tiles, dialogs) pick it up too.
///
/// | Design   | Size / weight | Material role    | Shortcut          |
/// |----------|---------------|------------------|-------------------|
/// | Display  | 28 / bold     | headlineMedium   | `BhetText.display`  |
/// | Title    | 22 / semibold | titleLarge       | `BhetText.title`    |
/// | Subtitle | 16 / semibold | titleMedium      | `BhetText.subtitle` |
/// | Body     | 14 / regular  | bodyMedium       | `BhetText.body`     |
/// | Caption  | 12 / regular  | bodySmall        | `BhetText.caption`  |
TextTheme bhetTextTheme(Color primary, Color secondary) {
  TextStyle style(
    double size,
    FontWeight weight, {
    double height = 1.35,
    double spacing = 0,
    Color? color,
  }) => TextStyle(
    fontFamily: bhetFontFamily,
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    color: color ?? primary,
  );

  return TextTheme(
    displayLarge: style(40, FontWeight.w800, height: 1.15, spacing: -0.5),
    displayMedium: style(34, FontWeight.w800, height: 1.15, spacing: -0.5),
    displaySmall: style(30, FontWeight.w700, height: 1.2, spacing: -0.25),
    headlineLarge: style(30, FontWeight.w700, height: 1.2, spacing: -0.25),
    headlineMedium: style(28, FontWeight.w700, height: 1.2, spacing: -0.25),
    headlineSmall: style(24, FontWeight.w700, height: 1.25),
    titleLarge: style(22, FontWeight.w600, height: 1.27),
    titleMedium: style(16, FontWeight.w600, height: 1.4),
    titleSmall: style(14, FontWeight.w600, height: 1.4),
    bodyLarge: style(16, FontWeight.w400, height: 1.5),
    bodyMedium: style(14, FontWeight.w400, height: 1.45),
    bodySmall: style(12, FontWeight.w400, height: 1.4, color: secondary),
    labelLarge: style(14, FontWeight.w600, height: 1.3),
    labelMedium: style(12, FontWeight.w600, height: 1.3),
    labelSmall: style(11, FontWeight.w500, height: 1.3, spacing: 0.2),
  );
}

/// Shortcuts for the five design styles, read from the current theme.
extension BhetText on BuildContext {
  TextTheme get _text => Theme.of(this).textTheme;

  TextStyle get display => _text.headlineMedium!;
  TextStyle get title => _text.titleLarge!;
  TextStyle get subtitle => _text.titleMedium!;
  TextStyle get body => _text.bodyMedium!;
  TextStyle get caption => _text.bodySmall!;
}
