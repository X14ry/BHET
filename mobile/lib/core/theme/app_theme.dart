import 'package:flutter/material.dart';

import 'colors.dart';
import 'spacing.dart';
import 'transitions.dart';
import 'typography.dart';

/// Material 3 themes built from the BHET design tokens ([BhetColors]).
/// Light matches the Figma screens; dark uses lighter brand tints on
/// near-black teal surfaces with the same shapes and type.
abstract final class AppTheme {
  static ThemeData light() => _build(_lightScheme());
  static ThemeData dark() => _build(_darkScheme());

  static ColorScheme _lightScheme() {
    // fromSeed fills the container and tone roles; the design colours then
    // replace the roles the screens use.
    return ColorScheme.fromSeed(
      seedColor: BhetColors.pink,
      brightness: Brightness.light,
    ).copyWith(
      primary: BhetColors.pinkStrong,
      onPrimary: Colors.white,
      primaryContainer: BhetColors.pinkSoft,
      onPrimaryContainer: const Color(0xFF6A0A35),
      secondary: BhetColors.teal,
      onSecondary: Colors.white,
      secondaryContainer: BhetColors.tealSoft,
      onSecondaryContainer: const Color(0xFF05505B),
      tertiary: BhetColors.tealDark,
      onTertiary: Colors.white,
      error: BhetColors.danger,
      onError: Colors.white,
      errorContainer: BhetColors.dangerSoft,
      onErrorContainer: const Color(0xFF7A1414),
      surface: BhetColors.background,
      onSurface: BhetColors.textPrimary,
      onSurfaceVariant: BhetColors.textSecondary,
      surfaceContainerLowest: BhetColors.surface,
      surfaceContainerLow: BhetColors.surface,
      surfaceContainer: const Color(0xFFF6FAFA),
      surfaceContainerHigh: const Color(0xFFE9F2F2),
      surfaceContainerHighest: const Color(0xFFE2ECEC),
      outline: const Color(0xFF8C9799),
      outlineVariant: BhetColors.border,
      inverseSurface: const Color(0xFF1E2A2C),
      onInverseSurface: const Color(0xFFEFF5F5),
      shadow: Colors.black,
      scrim: Colors.black,
    );
  }

  static ColorScheme _darkScheme() {
    return ColorScheme.fromSeed(
      seedColor: BhetColors.pink,
      brightness: Brightness.dark,
    ).copyWith(
      primary: BhetColors.pinkOnDark,
      onPrimary: const Color(0xFF4A0024),
      primaryContainer: const Color(0xFF5C1236),
      onPrimaryContainer: const Color(0xFFFFD9E6),
      secondary: BhetColors.tealOnDark,
      onSecondary: const Color(0xFF00363D),
      secondaryContainer: const Color(0xFF0F4A53),
      onSecondaryContainer: const Color(0xFFB4E6EB),
      tertiary: const Color(0xFF9ED8DF),
      onTertiary: const Color(0xFF00363D),
      error: BhetColors.dangerOnDark,
      onError: const Color(0xFF5C0000),
      errorContainer: const Color(0xFF5A1717),
      onErrorContainer: const Color(0xFFFFDAD6),
      surface: BhetColors.backgroundDark,
      onSurface: BhetColors.textPrimaryDark,
      onSurfaceVariant: BhetColors.textSecondaryDark,
      surfaceContainerLowest: BhetColors.surfaceDark,
      surfaceContainerLow: BhetColors.surfaceDark,
      surfaceContainer: const Color(0xFF1B2529),
      surfaceContainerHigh: BhetColors.surfaceDarkHigh,
      surfaceContainerHighest: const Color(0xFF2A363B),
      outline: const Color(0xFF6F7C80),
      outlineVariant: BhetColors.borderDark,
      inverseSurface: BhetColors.textPrimaryDark,
      onInverseSurface: const Color(0xFF1E2A2C),
      shadow: Colors.black,
      scrim: Colors.black,
    );
  }

  static ThemeData _build(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    final text = bhetTextTheme(scheme.onSurface, scheme.onSurfaceVariant);
    final card = scheme.surfaceContainerLowest;
    final disabledText = dark
        ? BhetColors.textDisabledDark
        : BhetColors.textDisabled;
    const buttonSize = Size(Spacing.minTouchTarget, Spacing.buttonHeight);
    const buttonShape = RoundedRectangleBorder(borderRadius: Radii.buttonAll);
    const buttonPadding = EdgeInsets.symmetric(
      horizontal: Spacing.lg,
      vertical: Spacing.sm + 6,
    );
    final buttonText = text.titleMedium;

    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: Radii.inputAll,
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: scheme.brightness,
      fontFamily: bhetFontFamily,
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
      disabledColor: disabledText,
      dividerColor: scheme.outlineVariant,
      // Keeps every tappable control at least 48 x 48 dp.
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      extensions: [dark ? StatusColors.dark : StatusColors.light],
      pageTransitionsTheme: BhetTransitions.theme,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        shadowColor: scheme.outlineVariant,
        centerTitle: false,
        titleSpacing: Spacing.md,
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.cardAll,
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        border: inputBorder(scheme.outlineVariant),
        enabledBorder: inputBorder(scheme.outlineVariant),
        focusedBorder: inputBorder(scheme.primary, 2),
        errorBorder: inputBorder(scheme.error),
        focusedErrorBorder: inputBorder(scheme.error, 2),
        disabledBorder: inputBorder(
          scheme.outlineVariant.withValues(alpha: 0.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.md,
        ),
        labelStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith(
          (states) => text.bodyMedium!.copyWith(
            color: states.contains(WidgetState.error)
                ? scheme.error
                : states.contains(WidgetState.focused)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
        hintStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        // Helper and error text wrap instead of being cut off at large font sizes.
        helperMaxLines: 3,
        errorMaxLines: 3,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: buttonText,
          disabledBackgroundColor: scheme.onSurface.withValues(alpha: 0.08),
          disabledForegroundColor: scheme.onSurfaceVariant,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style:
            OutlinedButton.styleFrom(
              minimumSize: buttonSize,
              padding: buttonPadding,
              shape: buttonShape,
              textStyle: buttonText,
              foregroundColor: scheme.primary,
              backgroundColor: card,
              side: BorderSide(color: scheme.primary, width: 1.5),
            ).copyWith(
              side: WidgetStateProperty.resolveWith(
                (states) => BorderSide(
                  color: states.contains(WidgetState.disabled)
                      ? scheme.outlineVariant
                      : scheme.primary,
                  width: 1.5,
                ),
              ),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size.square(Spacing.minTouchTarget),
          foregroundColor: scheme.primary,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(Spacing.minTouchTarget),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: const CircleBorder(),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outlineVariant),
        backgroundColor: card,
        selectedColor: scheme.primary,
        disabledColor: scheme.onSurface.withValues(alpha: 0.06),
        checkmarkColor: scheme.onPrimary,
        labelStyle: text.labelLarge,
        secondaryLabelStyle: text.labelLarge?.copyWith(color: scheme.onPrimary),
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm,
          vertical: Spacing.xs + 2,
        ),
        showCheckmark: true,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: text.titleSmall,
        subtitleTextStyle: text.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: Spacing.md),
        minVerticalPadding: Spacing.sm + 4,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelMedium!.copyWith(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: card,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Radii.sheet),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(Radii.photo)),
        ),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(borderRadius: Radii.inputAll),
        contentTextStyle: text.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: scheme.primary,
        textColor: scheme.onPrimary,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.outlineVariant,
        circularTrackColor: Colors.transparent,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.outlineVariant,
        thumbColor: scheme.primary,
        overlayColor: scheme.primary.withValues(alpha: 0.12),
        valueIndicatorColor: scheme.primary,
        valueIndicatorTextStyle: text.labelMedium?.copyWith(
          color: scheme.onPrimary,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.onPrimary
              : scheme.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.surfaceContainerHighest,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(4)),
        ),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : Colors.transparent,
        ),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
          textStyle: text.labelLarge,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        textStyle: text.bodySmall?.copyWith(color: scheme.onInverseSurface),
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: const BorderRadius.all(Radius.circular(Radii.sm)),
        ),
      ),
    );
  }
}
