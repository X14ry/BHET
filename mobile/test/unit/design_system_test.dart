import 'package:bhet/core/router/app_router.dart';
import 'package:bhet/core/theme/app_theme.dart';
import 'package:bhet/core/theme/colors.dart';
import 'package:bhet/core/utils/money.dart';
import 'package:bhet/features/auth/providers/auth_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG contrast ratio between two opaque colours.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('theme tokens', () {
    test('light theme uses the Figma colours', () {
      final theme = AppTheme.light();
      final scheme = theme.colorScheme;
      expect(scheme.primary, BhetColors.pinkStrong);
      expect(scheme.secondary, BhetColors.teal);
      expect(scheme.error, BhetColors.danger);
      expect(theme.scaffoldBackgroundColor, BhetColors.background);
      expect(scheme.surfaceContainerLowest, BhetColors.surface);
      expect(scheme.outlineVariant, BhetColors.border);
      expect(scheme.onSurface, BhetColors.textPrimary);
      expect(scheme.onSurfaceVariant, BhetColors.textSecondary);
      expect(theme.textTheme.headlineMedium!.fontSize, 28);
      expect(theme.textTheme.headlineMedium!.fontWeight, FontWeight.w700);
      expect(theme.textTheme.titleLarge!.fontSize, 22);
      expect(theme.textTheme.titleMedium!.fontSize, 16);
      expect(theme.textTheme.bodyMedium!.fontSize, 14);
      expect(theme.textTheme.bodySmall!.fontSize, 12);
      expect(theme.textTheme.bodyMedium!.fontFamily, 'PlusJakartaSans');
    });

    for (final (name, theme) in [
      ('light', AppTheme.light()),
      ('dark', AppTheme.dark()),
    ]) {
      test('$name theme text and buttons reach WCAG AA (4.5:1)', () {
        final s = theme.colorScheme;
        final status = theme.extension<StatusColors>()!;
        final pairs = {
          'onPrimary/primary': (s.onPrimary, s.primary),
          'onSecondary/secondary': (s.onSecondary, s.secondary),
          'onError/error': (s.onError, s.error),
          'onSurface/surface': (s.onSurface, s.surface),
          'onSurfaceVariant/surface': (s.onSurfaceVariant, s.surface),
          'onSurfaceVariant/card': (
            s.onSurfaceVariant,
            s.surfaceContainerLowest,
          ),
          'primary/card (pink text)': (s.primary, s.surfaceContainerLowest),
          'primary/background (pink text)': (s.primary, s.surface),
          'onSurfaceVariant/grey fill': (
            s.onSurfaceVariant,
            s.surfaceContainerHigh,
          ),
          'onSurface/grey fill': (s.onSurface, s.surfaceContainerHighest),
          'secondary/card (teal text)': (s.secondary, s.surfaceContainerLowest),
          'error/card (red text)': (s.error, s.surfaceContainerLowest),
          'onPrimaryContainer': (s.onPrimaryContainer, s.primaryContainer),
          'onSecondaryContainer': (
            s.onSecondaryContainer,
            s.secondaryContainer,
          ),
          'onErrorContainer': (s.onErrorContainer, s.errorContainer),
          'onSuccess': (status.onSuccess, status.success),
          'onWarning': (status.onWarning, status.warning),
          'onInfo': (status.onInfo, status.info),
        };
        for (final MapEntry(key: label, value: (fg, bg)) in pairs.entries) {
          expect(
            contrast(fg, bg),
            greaterThanOrEqualTo(4.5),
            reason: '$name $label is ${contrast(fg, bg).toStringAsFixed(2)}',
          );
        }
      });
    }

    test('the Figma pink is kept for large areas (3:1 with white)', () {
      expect(contrast(Colors.white, BhetColors.pink), greaterThanOrEqualTo(3));
    });
  });

  group('formatNpr', () {
    test('uses lakh grouping and drops zero paisa', () {
      expect(formatNpr(0), 'Rs 0');
      expect(formatNpr(1200), 'Rs 1,200');
      expect(formatNpr(125000), 'Rs 1,25,000');
      expect(formatNpr(284.5), 'Rs 284.50');
      expect(formatNpr(-50), '-Rs 50');
    });

    test('always shows paisa when asked (receipts, wallet)', () {
      expect(formatNpr(284, alwaysDecimals: true), 'Rs 284.00');
      expect(formatNpr(1234567.891, alwaysDecimals: true), 'Rs 12,34,567.89');
    });
  });

  group('component gallery route', () {
    String? go(bool allowDevRoutes) => resolveRedirect(
      location: AppRoutes.devComponents,
      auth: const AuthSignedOut(),
      onboardingSeen: const AsyncData(true),
      allowDevRoutes: allowDevRoutes,
    );

    test('opens without an account in debug builds', () {
      expect(go(true), isNull);
      expect(
        resolveRedirect(
          location: AppRoutes.devComponents,
          auth: const AuthRestoring(),
          onboardingSeen: const AsyncLoading(),
        ),
        isNull,
      );
    });

    test('is treated like any private page when dev routes are off', () {
      expect(go(false), AppRoutes.login);
    });
  });
}
