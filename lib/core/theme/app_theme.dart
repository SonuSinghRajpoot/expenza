import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_design.dart';
import 'app_text_styles.dart';

/// AppTheme defines modern Material 3 theme configurations for both
/// Light and Dark modes conforming to Android edge-to-edge guidelines.
class AppTheme {
  /// Light Theme Configuration
  /// Material 3's default off-state thumb uses `outline`, which matches the
  /// track colour in this palette and made the thumb invisible. Use an
  /// explicit mid-grey thumb and outline when off, and a white thumb on the
  /// primary track when on, so both states are clearly visible.
  /// Android: predictive back (the previous screen peeks in during a back
  /// swipe). Other platforms keep Flutter's defaults.
  static const _pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: ZoomPageTransitionsBuilder(),
      TargetPlatform.linux: ZoomPageTransitionsBuilder(),
    },
  );

  static SwitchThemeData _switchTheme(
    ColorScheme scheme, {
    required Color offThumb,
  }) {
    return SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return offThumb.withValues(alpha: 0.5);
        }
        return states.contains(WidgetState.selected) ? scheme.onPrimary : offThumb;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return states.contains(WidgetState.disabled)
              ? scheme.primary.withValues(alpha: 0.4)
              : scheme.primary;
        }
        return scheme.surfaceContainerHighest;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        return states.contains(WidgetState.selected) ? Colors.transparent : offThumb;
      }),
    );
  }

  /// Material 3 dialogs: 28 dp corners, surfaceContainerHigh, headline title,
  /// supporting text in onSurfaceVariant, text-button actions at the bottom
  /// right. Width follows the M3 default (280–560 dp with side insets).
  static DialogThemeData _dialogTheme(ColorScheme scheme) {
    return DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TextStyle(
        fontFamily: AppTextStyles.fontFamily,
        fontSize: 22,
        fontWeight: FontWeight.w500,
        color: scheme.onSurface,
      ),
      contentTextStyle: TextStyle(
        fontFamily: AppTextStyles.fontFamily,
        fontSize: 14,
        height: 1.43,
        color: scheme.onSurfaceVariant,
      ),
      iconColor: scheme.secondary,
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    );
  }

  /// Material 3 modal bottom sheets: 28 dp top corners, drag handle.
  static BottomSheetThemeData _bottomSheetTheme(ColorScheme scheme) {
    return BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: scheme.surfaceContainerLow,
      elevation: 1,
      modalElevation: 1,
      showDragHandle: true,
      dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    );
  }

  /// Material 3 snackbars: floating, inverse surface, 4 dp corners, action in
  /// inversePrimary. Messages are neutral (no red/orange/green backgrounds).
  static SnackBarThemeData _snackBarTheme(ColorScheme scheme) {
    return SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(
        fontFamily: AppTextStyles.fontFamily,
        color: scheme.onInverseSurface,
        fontSize: 14,
      ),
      actionTextColor: scheme.inversePrimary,
      closeIconColor: scheme.onInverseSurface,
      elevation: 6,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    );
  }

  static ColorScheme _withWallpaper(ColorScheme base, ColorScheme? w) {
    if (w == null) return base;
    return base.copyWith(
      primary: w.primary,
      onPrimary: w.onPrimary,
      primaryContainer: w.primaryContainer,
      onPrimaryContainer: w.onPrimaryContainer,
      secondary: w.secondary,
      onSecondary: w.onSecondary,
      secondaryContainer: w.secondaryContainer,
      onSecondaryContainer: w.onSecondaryContainer,
      tertiary: w.tertiary,
      onTertiary: w.onTertiary,
      tertiaryContainer: w.tertiaryContainer,
      onTertiaryContainer: w.onTertiaryContainer,
      inversePrimary: w.inversePrimary,
    );
  }

  static ThemeData get lightTheme => light();

  /// [wallpaper]: Android's wallpaper colours (Material You). Only the
  /// accent roles are taken from it; surfaces and text stay neutral.
  static ThemeData light([ColorScheme? wallpaper]) {
    final colorScheme = _withWallpaper(const ColorScheme(
      brightness: Brightness.light,
      primary: AppDesign.primary,
      onPrimary: Colors.white,
      secondary: AppDesign.secondary,
      onSecondary: Colors.white,
      error: AppDesign.error,
      onError: Colors.white,
      surface: AppDesign.surfaceElevated,
      onSurface: AppDesign.textPrimary,
      surfaceContainerLowest: AppDesign.surfaceElevated,
      surfaceContainerLow: AppDesign.surface,
      surfaceContainer: AppDesign.surface,
      surfaceContainerHigh: Color(0xFFF1F5F9),
      surfaceContainerHighest: Color(0xFFE2E8F0),
      outline: AppDesign.borderDefault,
      outlineVariant: Color(0xFFCBD5E1),
      onSurfaceVariant: AppDesign.textSecondary,
      // Material 3 container roles (tonal buttons, chips, badges). Kept in
      // the brand blue family so tonal components match primary actions.
      primaryContainer: Color(0xFFDBEAFE),
      onPrimaryContainer: Color(0xFF1E3A8A),
      secondaryContainer: Color(0xFFDBEAFE),
      onSecondaryContainer: Color(0xFF1E3A8A),
      errorContainer: Color(0xFFFEE2E2),
      onErrorContainer: Color(0xFF7F1D1D),
      inverseSurface: Color(0xFF1E293B),
      onInverseSurface: Color(0xFFF1F5F9),
      inversePrimary: Color(0xFF93C5FD),
    ), wallpaper);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppDesign.surface,
      switchTheme: _switchTheme(colorScheme, offThumb: const Color(0xFF94A3B8)),
      dialogTheme: _dialogTheme(colorScheme),
      bottomSheetTheme: _bottomSheetTheme(colorScheme),
      snackBarTheme: _snackBarTheme(colorScheme),
      fontFamily: AppTextStyles.fontFamily,
      textTheme: ThemeData.light().textTheme.apply(
        fontFamily: AppTextStyles.fontFamily,
        bodyColor: AppDesign.textPrimary,
        displayColor: AppDesign.textPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppDesign.surfaceElevated,
        foregroundColor: AppDesign.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        iconTheme: IconThemeData(color: AppDesign.textPrimary),
      ),
      pageTransitionsTheme: _pageTransitions,
      // Current Material 3 progress indicators: rounded ends, a gap
      // between track and indicator, and a stop dot on linear bars.
      // ignore: deprecated_member_use
      progressIndicatorTheme: const ProgressIndicatorThemeData(year2023: false),
      cardTheme: CardThemeData(
        elevation: 0,
        color: AppDesign.surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDesign.itemBorderRadius),
          side: const BorderSide(color: AppDesign.borderDefault),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppDesign.borderDefault,
        thickness: 1,
        space: 1,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
            ),
          ),
        ),
      ),
    );
  }

  /// Dark Theme Configuration (Standard Material 3 Neutral Charcoal)
  static ThemeData get darkTheme => dark();

  static ThemeData dark([ColorScheme? wallpaper]) {
    final colorScheme = _withWallpaper(const ColorScheme(
      brightness: Brightness.dark,
      primary: AppDesign.primaryDark,
      onPrimary: Colors.white,
      secondary: AppDesign.secondaryDark,
      onSecondary: Colors.white,
      error: AppDesign.errorDark,
      onError: Colors.white,
      surface: AppDesign.darkSurfaceElevated,
      onSurface: AppDesign.darkTextPrimary,
      surfaceContainerLowest: Color(0xFF0D0D0D),
      surfaceContainerLow: AppDesign.darkSurface,
      surfaceContainer: AppDesign.darkSurfaceElevated,
      surfaceContainerHigh: AppDesign.darkSurfaceContainerHigh,
      surfaceContainerHighest: Color(0xFF333333),
      outline: AppDesign.darkBorderDefault,
      outlineVariant: Color(0xFF383838),
      onSurfaceVariant: AppDesign.darkTextSecondary,
      primaryContainer: Color(0xFF1E3A8A),
      onPrimaryContainer: Color(0xFFDBEAFE),
      secondaryContainer: Color(0xFF1E3A8A),
      onSecondaryContainer: Color(0xFFDBEAFE),
      errorContainer: Color(0xFF7F1D1D),
      onErrorContainer: Color(0xFFFEE2E2),
      inverseSurface: Color(0xFFE5E7EB),
      onInverseSurface: Color(0xFF1E1E1E),
      inversePrimary: AppDesign.primary,
    ), wallpaper);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppDesign.darkSurface,
      switchTheme: _switchTheme(colorScheme, offThumb: const Color(0xFF8A8A8A)),
      dialogTheme: _dialogTheme(colorScheme),
      bottomSheetTheme: _bottomSheetTheme(colorScheme),
      snackBarTheme: _snackBarTheme(colorScheme),
      fontFamily: AppTextStyles.fontFamily,
      textTheme: ThemeData.dark().textTheme.apply(
        fontFamily: AppTextStyles.fontFamily,
        bodyColor: AppDesign.darkTextPrimary,
        displayColor: AppDesign.darkTextPrimary,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppDesign.darkSurfaceElevated,
        foregroundColor: AppDesign.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        iconTheme: IconThemeData(color: AppDesign.darkTextPrimary),
      ),
      pageTransitionsTheme: _pageTransitions,
      // Current Material 3 progress indicators: rounded ends, a gap
      // between track and indicator, and a stop dot on linear bars.
      // ignore: deprecated_member_use
      progressIndicatorTheme: const ProgressIndicatorThemeData(year2023: false),
      cardTheme: CardThemeData(
        elevation: 0,
        color: AppDesign.darkSurfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDesign.itemBorderRadius),
          side: const BorderSide(color: AppDesign.darkBorderDefault),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppDesign.darkBorderDefault,
        thickness: 1,
        space: 1,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppDesign.buttonBorderRadius),
            ),
          ),
        ),
      ),
    );
  }

  /// Returns the corresponding edge-to-edge SystemUiOverlayStyle for a given Brightness
  static SystemUiOverlayStyle getSystemUiOverlayStyle(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    );
  }
}
