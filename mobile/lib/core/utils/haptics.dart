import 'package:flutter/services.dart';

/// Short vibrations for the moments that matter. The phone's own setting
/// ("Touch feedback" / "Vibration") still decides whether they are felt.
abstract final class Haptics {
  /// A like (swipe right or the heart button).
  static Future<void> like() => HapticFeedback.mediumImpact();

  /// A pass or hide: lighter than a like.
  static Future<void> pass() => HapticFeedback.selectionClick();

  /// Both people liked each other.
  static Future<void> match() => HapticFeedback.heavyImpact();
}
