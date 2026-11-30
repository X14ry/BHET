/// One spacing scale for the whole app (multiples of 4 logical pixels).
abstract final class Spacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  /// Minimum size of anything tappable (accessibility guideline: 48 x 48 dp).
  static const double minTouchTarget = 48;

  /// Forms and text never stretch wider than this on tablets.
  static const double maxContentWidth = 480;
}
