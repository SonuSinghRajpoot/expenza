import 'package:flutter/material.dart';
import 'app_design.dart';

/// AppTextStyles contains semantic typography tokens
/// to ensure text styling consistency across the entire application in Light and Dark modes.
class AppTextStyles {
  /// The app's only font, bundled in assets/fonts (no internet needed).
  static const String fontFamily = 'ExpenzaSans'; // Google Sans Flex

  // --- STATIC BASE STYLES (Light default / Theme-inheritable) ---

  // Headlines
  static TextStyle get headline1 => TextStyle(
        fontFamily: fontFamily,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: AppDesign.textPrimary,
      );

  static TextStyle get headline2 => TextStyle(
        fontFamily: fontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: AppDesign.textPrimary,
      );

  static TextStyle get headline3 => TextStyle(
        fontFamily: fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: AppDesign.textPrimary,
      );

  // Body Text
  static TextStyle get bodyLarge => TextStyle(
        fontFamily: fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: AppDesign.textPrimary,
      );

  static TextStyle get bodyMedium => TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: AppDesign.textPrimary,
      );

  static TextStyle get bodySmall => TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppDesign.textSecondary,
      );

  // Labels/Captions
  static TextStyle get labelMedium => TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppDesign.textSecondary,
      );

  static TextStyle get caption => TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppDesign.textTertiary,
      );

  // --- CONTEXT-AWARE DYNAMIC STYLES ---

  static TextStyle headline1Of(BuildContext context) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: AppDesign.textPrimaryOf(context),
      );

  static TextStyle headline2Of(BuildContext context) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: AppDesign.textPrimaryOf(context),
      );

  static TextStyle headline3Of(BuildContext context) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: AppDesign.textPrimaryOf(context),
      );

  static TextStyle bodyLargeOf(BuildContext context) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w500,
        color: AppDesign.textPrimaryOf(context),
      );

  static TextStyle bodyMediumOf(BuildContext context) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: AppDesign.textPrimaryOf(context),
      );

  static TextStyle bodySmallOf(BuildContext context) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppDesign.textSecondaryOf(context),
      );

  static TextStyle labelMediumOf(BuildContext context) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppDesign.textSecondaryOf(context),
      );

  static TextStyle captionOf(BuildContext context) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppDesign.textTertiaryOf(context),
      );
}
