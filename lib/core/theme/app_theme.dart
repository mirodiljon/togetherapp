import 'package:flutter/material.dart';

abstract final class TogetherColors {
  static const primary = Color(0xFF8B78D6);
  static const primaryDeep = Color(0xFF755FC4);
  static const lightBackground = Color(0xFFF8F7FC);
  static const darkBackground = Color(0xFF14131B);
  static const lightSurface = Color(0xFFFFFFFF);
  static const darkSurface = Color(0xFF211F2B);
  static const lightText = Color(0xFF292536);
  static const darkText = Color(0xFFF4F1FA);
  static const muted = Color(0xFF8A8793);
  static const online = Color(0xFF43B987);
  static const warning = Color(0xFFF3B65A);
  static const error = Color(0xFFE8737B);
  static const borderLight = Color(0xFFEAE7F1);
  static const borderDark = Color(0xFF373342);
}

abstract final class TogetherTheme {
  static ThemeData get light => _buildTheme(Brightness.light);

  static ThemeData get dark => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final background = isDark
        ? TogetherColors.darkBackground
        : TogetherColors.lightBackground;
    final surface = isDark
        ? TogetherColors.darkSurface
        : TogetherColors.lightSurface;
    final foreground = isDark
        ? TogetherColors.darkText
        : TogetherColors.lightText;
    final border = isDark
        ? TogetherColors.borderDark
        : TogetherColors.borderLight;
    final scheme = ColorScheme.fromSeed(
      seedColor: TogetherColors.primary,
      brightness: brightness,
      surface: surface,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Inter',
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: foreground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: foreground,
          fontFamily: 'Inter',
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: TextStyle(color: foreground.withValues(alpha: 0.62)),
        hintStyle: TextStyle(color: foreground.withValues(alpha: 0.42)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: TogetherColors.primary,
            width: 1.5,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TogetherColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: TogetherColors.primary,
          minimumSize: const Size(0, 46),
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: TogetherColors.primary,
        foregroundColor: Colors.white,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: TogetherColors.primary.withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return TextStyle(
            color: states.contains(WidgetState.selected)
                ? TogetherColors.primary
                : foreground.withValues(alpha: 0.6),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          );
        }),
      ),
    );
  }
}
