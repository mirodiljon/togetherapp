import 'dart:ui';
import 'package:flutter/material.dart';
import 'together_colors.dart';

abstract final class TogetherGlass {
  // Glass blur strengths
  static const double blurLight = 20.0;
  static const double blurStrong = 30.0;
  static const double blurSubtle = 10.0;

  // Glass opacity
  static const double opacityLight = 0.7;
  static const double opacityMedium = 0.85;
  static const double opacityStrong = 0.95;

  // Border radius
  static const double radiusSmall = 12.0;
  static const double radiusMedium = 16.0;
  static const double radiusLarge = 24.0;
  static const double radiusXLarge = 32.0;

  // Elevation shadows
  static const List<BoxShadow> shadowSubtle = [
    BoxShadow(
      color: Color(0x0A000000),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> shadowMedium = [
    BoxShadow(
      color: Color(0x14000000),
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
    BoxShadow(
      color: Color(0x0A000000),
      blurRadius: 4,
      offset: Offset(0, 1),
    ),
  ];

  static const List<BoxShadow> shadowStrong = [
    BoxShadow(
      color: Color(0x1A000000),
      blurRadius: 24,
      offset: Offset(0, 8),
    ),
    BoxShadow(
      color: Color(0x0F000000),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> shadowDarkSubtle = [
    BoxShadow(
      color: Color(0x33000000),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> shadowDarkMedium = [
    BoxShadow(
      color: Color(0x4D000000),
      blurRadius: 16,
      offset: Offset(0, 4),
    ),
    BoxShadow(
      color: Color(0x33000000),
      blurRadius: 4,
      offset: Offset(0, 1),
    ),
  ];

  // Glass container builder for light mode
  static Widget glassLight({
    required Widget child,
    double blur = blurLight,
    double opacity = opacityMedium,
    double radius = radiusMedium,
    List<BoxShadow>? shadows,
    Color? borderColor,
    EdgeInsetsGeometry? padding,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: TogetherColors.glassLight.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: borderColor ?? TogetherColors.glassBorderLight,
              width: 1,
            ),
            boxShadow: shadows ?? shadowMedium,
          ),
          child: child,
        ),
      ),
    );
  }

  // Glass container builder for dark mode
  static Widget glassDark({
    required Widget child,
    double blur = blurLight,
    double opacity = opacityMedium,
    double radius = radiusMedium,
    List<BoxShadow>? shadows,
    Color? borderColor,
    EdgeInsetsGeometry? padding,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: TogetherColors.glassDark.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: borderColor ?? TogetherColors.glassBorderDark,
              width: 1,
            ),
            boxShadow: shadows ?? shadowDarkMedium,
          ),
          child: child,
        ),
      ),
    );
  }

  // Responsive glass that adapts to theme
  static Widget adaptive({
    required BuildContext context,
    required Widget child,
    double blur = blurLight,
    double opacity = opacityMedium,
    double radius = radiusMedium,
    List<BoxShadow>? shadowsLight,
    List<BoxShadow>? shadowsDark,
    Color? borderColorLight,
    Color? borderColorDark,
    EdgeInsetsGeometry? padding,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark
        ? glassDark(
            child: child,
            blur: blur,
            opacity: opacity,
            radius: radius,
            shadows: shadowsDark,
            borderColor: borderColorDark,
            padding: padding,
          )
        : glassLight(
            child: child,
            blur: blur,
            opacity: opacity,
            radius: radius,
            shadows: shadowsLight,
            borderColor: borderColorLight,
            padding: padding,
          );
  }

  // Low-performance fallback (no blur)
  static Widget glassFallback({
    required BuildContext context,
    required Widget child,
    double opacity = opacityStrong,
    double radius = radiusMedium,
    Color? borderColor,
    EdgeInsetsGeometry? padding,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: isDark
            ? TogetherColors.darkSurface.withValues(alpha: opacity)
            : TogetherColors.lightSurface.withValues(alpha: opacity),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: borderColor ?? (isDark ? TogetherColors.darkBorder : TogetherColors.lightBorder),
          width: 1,
        ),
      ),
      child: child,
    );
  }
}

