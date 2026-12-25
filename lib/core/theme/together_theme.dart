
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'together_colors.dart';
import 'together_typography.dart';
import 'together_glass.dart';

abstract final class TogetherTheme {
  static ThemeData get light => _buildTheme(Brightness.light);
  static ThemeData get dark => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: TogetherColors.primary,
      brightness: brightness,
      surface: isDark ? TogetherColors.darkSurface : TogetherColors.lightSurface,
      primary: TogetherColors.primary,
      secondary: TogetherColors.secondary,
      tertiary: TogetherColors.accent,
      error: TogetherColors.error,
      surfaceContainerHighest: isDark
          ? TogetherColors.darkSurfaceVariant
          : TogetherColors.lightSurfaceVariant,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: TogetherTypography.fontFamily,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark
          ? TogetherColors.darkBackground
          : TogetherColors.lightBackground,

      // App bar
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: isDark ? TogetherColors.darkText : TogetherColors.lightText,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TogetherTypography.titleLarge.copyWith(
          color: isDark ? TogetherColors.darkText : TogetherColors.lightText,
          fontWeight: FontWeight.w700,
        ),
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),

      // Cards
      cardTheme: CardThemeData(
        color: Colors.transparent,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TogetherGlass.radiusMedium),
        ),
        margin: EdgeInsets.zero,
      ),

      // Input fields
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? TogetherColors.darkSurface.withValues(alpha: 0.8)
            : TogetherColors.lightSurface.withValues(alpha: 0.8),
        labelStyle: TogetherTypography.bodyMedium.copyWith(
          color: (isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary),
        ),
        hintStyle: TogetherTypography.bodyMedium.copyWith(
          color: (isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary).withValues(alpha: 0.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
          borderSide: BorderSide.none,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
          borderSide: BorderSide.none,
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
          borderSide: BorderSide.none,
        ),
      ),

      // Buttons
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TogetherColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
          ),
          textStyle: TogetherTypography.labelLarge,
          elevation: 0,
          shadowColor: Colors.transparent,
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: TogetherColors.primary,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          side: BorderSide(
            color: isDark ? TogetherColors.darkBorderStrong : TogetherColors.lightBorderStrong,
            width: 1.5,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
          ),
          textStyle: TogetherTypography.labelLarge,
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: TogetherColors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
          ),
          textStyle: TogetherTypography.labelMedium,
        ),
      ),
    );
  }
}

class _DarkColors {
  final Color background = TogetherColors.darkBackground;
  final Color surface = TogetherColors.darkSurface;
  final Color surfaceVariant = TogetherColors.darkSurfaceVariant;
  final Color text = TogetherColors.darkText;
  final Color textSecondary = TogetherColors.darkTextSecondary;
  final Color border = TogetherColors.darkBorder;
  final Color borderStrong = TogetherColors.darkBorderStrong;
}

class _LightColors {
  final Color background = TogetherColors.lightBackground;
  final Color surface = TogetherColors.lightSurface;
  final Color surfaceVariant = TogetherColors.lightSurfaceVariant;
  final Color text = TogetherColors.lightText;
  final Color textSecondary = TogetherColors.lightTextSecondary;
  final Color border = TogetherColors.lightBorder;
  final Color borderStrong = TogetherColors.lightBorderStrong;
}
