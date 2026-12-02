import 'package:flutter/painting.dart';

/// One spacing scale for the whole app (an 8-point grid with a 4 pt half step).
abstract final class Spacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  /// Minimum size of anything tappable (accessibility guideline: 48 x 48 dp).
  static const double minTouchTarget = 48;

  /// Height of full-width buttons.
  static const double buttonHeight = 52;

  /// Forms and text never stretch wider than this on tablets.
  static const double maxContentWidth = 480;
}

/// Corner radii from the design.
abstract final class Radii {
  static const double sm = 8;
  static const double input = 12;
  static const double button = 14;
  static const double card = 16;
  static const double photo = 20;
  static const double sheet = 24;
  static const double pill = 999;

  static const BorderRadius inputAll = BorderRadius.all(Radius.circular(input));
  static const BorderRadius buttonAll = BorderRadius.all(
    Radius.circular(button),
  );
  static const BorderRadius cardAll = BorderRadius.all(Radius.circular(card));
  static const BorderRadius photoAll = BorderRadius.all(Radius.circular(photo));
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));
}

/// Soft elevation used by cards, the bottom navigation and floating buttons.
abstract final class Shadows {
  /// Blur 12, 6% black (the Figma card shadow).
  static const card = [
    BoxShadow(color: Color(0x0F000000), blurRadius: 12, offset: Offset(0, 4)),
  ];

  /// Raised elements such as the centre navigation button.
  static const raised = [
    BoxShadow(color: Color(0x29000000), blurRadius: 16, offset: Offset(0, 6)),
  ];
}
