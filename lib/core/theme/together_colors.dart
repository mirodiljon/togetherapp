import 'package:flutter/material.dart';

/// Together "Soft Lavender" palette.
///
/// Brand values come from the project design spec (CLAUDE.md):
/// primary #8B78D6, light background #F8F7FC, dark background #14131B,
/// light surface #FFFFFF, dark surface #211F2B.
/// Keep these in sync with `app_theme.dart`.
abstract final class TogetherColors {
  // Brand colors
  static const primary = Color(0xFF8B78D6); // Soft lavender
  static const secondary = Color(0xFFB3A6E8); // Light lavender
  static const accent = Color(0xFFD58AA8); // Soft rose
  static const success = Color(0xFF43B987); // Green
  static const warning = Color(0xFFF3B65A); // Amber
  static const error = Color(0xFFE8737B); // Soft red

  // Light mode
  static const lightBackground = Color(0xFFF8F7FC);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceVariant = Color(0xFFF0EDF8);
  static const lightText = Color(0xFF292536);
  static const lightTextSecondary = Color(0xFF6E6A7C);
  static const lightBorder = Color(0xFFEAE7F1);
  static const lightBorderStrong = Color(0xFFD6D1E4);

  // Dark mode
  static const darkBackground = Color(0xFF14131B);
  static const darkSurface = Color(0xFF211F2B);
  static const darkSurfaceVariant = Color(0xFF2B2937);
  static const darkText = Color(0xFFF4F1FA);
  static const darkTextSecondary = Color(0xFFA9A4B8);
  static const darkBorder = Color(0xFF373342);
  static const darkBorderStrong = Color(0xFF4A4558);

  // Glass effects
  static const glassLight = Color(0xFFFFFFFF); // White for light glass
  static const glassDark = Color(0xFF2B2937); // Dark surface for dark glass
  static const glassBorderLight = Color(0x33FFFFFF); // 20% white
  static const glassBorderDark = Color(0x33FFFFFF); // 20% white for dark

  // Status colors
  static const online = Color(0xFF43B987);
  static const offline = Color(0xFF8A8793);

  // Gradients
  static const Gradient lightGradient = LinearGradient(
    colors: [Color(0xFFF8F7FC), Color(0xFFEEE9FB)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const Gradient darkGradient = LinearGradient(
    colors: [Color(0xFF14131B), Color(0xFF211F2B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const Gradient primaryGradient = LinearGradient(
    colors: [Color(0xFF8B78D6), Color(0xFFB3A6E8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  /// Darker than [primaryGradient]: white button labels need the contrast.
  static const Gradient buttonGradient = LinearGradient(
    colors: [Color(0xFF6F59BF), Color(0xFF8B78D6)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const Gradient accentGradient = LinearGradient(
    colors: [Color(0xFFD58AA8), Color(0xFFE2A9B7)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
