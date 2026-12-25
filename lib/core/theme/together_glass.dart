import 'package:flutter/material.dart';

import 'together_colors.dart';

abstract final class TogetherGlass {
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
    BoxShadow(color: Color(0x0A000000), blurRadius: 8, offset: Offset(0, 2)),
  ];

  static const List<BoxShadow> shadowMedium = [
    BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, 4)),
    BoxShadow(color: Color(0x0A000000), blurRadius: 4, offset: Offset(0, 1)),
  ];

  static const List<BoxShadow> shadowStrong = [
    BoxShadow(color: Color(0x1A000000), blurRadius: 24, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2)),
  ];

  static const List<BoxShadow> shadowDarkSubtle = [
    BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2)),
  ];

  static const List<BoxShadow> shadowDarkMedium = [
    BoxShadow(color: Color(0x4D000000), blurRadius: 16, offset: Offset(0, 4)),
    BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1)),
  ];

  /// The card surface used across the app.
  ///
  /// It is a plain translucent container on purpose. A `BackdropFilter` blur
  /// behind every card and chat bubble makes scrolling stutter on phones with
  /// a weak GPU, and the lavender background is smooth enough that a blur is
  /// not visible behind it anyway.
  static Widget adaptive({
    required BuildContext context,
    required Widget child,
    double opacity = opacityMedium,
    double radius = radiusMedium,
    List<BoxShadow>? shadowsLight,
    List<BoxShadow>? shadowsDark,
    Color? borderColorLight,
    Color? borderColorDark,
    EdgeInsetsGeometry? padding,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderRadius = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: isDark
            ? shadowsDark ?? shadowDarkSubtle
            : shadowsLight ?? shadowSubtle,
      ),
      child: Container(
        padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            (isDark ? TogetherColors.glassDark : TogetherColors.glassLight)
                .withValues(alpha: opacity),
            isDark
                ? TogetherColors.darkBackground
                : TogetherColors.lightBackground,
          ),
          borderRadius: borderRadius,
          border: Border.all(
            color: isDark
                ? borderColorDark ?? TogetherColors.darkBorder
                : borderColorLight ?? TogetherColors.lightBorder,
          ),
        ),
        // Ink effects (list tiles, buttons) need a Material below the colour.
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}
