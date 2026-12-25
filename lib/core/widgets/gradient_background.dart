import 'package:flutter/material.dart';

import '../theme/together_colors.dart';

/// Soft Lavender page background.
///
/// Follows the current theme: light background in light mode and dark
/// background in dark mode, unless [colors] is given.
class GradientBackground extends StatelessWidget {
  const GradientBackground({
    super.key,
    required this.child,
    this.colors,
    this.showDecorations = true,
  });

  final Widget child;
  final List<Color>? colors;
  final bool showDecorations;

  static const List<Color> _lightGradient = [
    TogetherColors.lightBackground,
    Color(0xFFF0EDF8),
    Color(0xFFEEE9FB),
  ];

  static const List<Color> _darkGradient = [
    TogetherColors.darkBackground,
    TogetherColors.darkSurface,
    TogetherColors.darkBackground,
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gradientColors = colors ?? (isDark ? _darkGradient : _lightGradient);
    final gradient = LinearGradient(
      colors: gradientColors,
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    return DecoratedBox(
      decoration: BoxDecoration(gradient: gradient),
      child: Stack(
        children: [
          if (showDecorations) ...[
            Positioned(
              top: -80,
              left: -60,
              child: _SoftCircle(
                diameter: 240,
                color: TogetherColors.primary.withValues(
                  alpha: isDark ? 0.22 : 0.28,
                ),
              ),
            ),
            Positioned(
              top: 120,
              right: -100,
              child: _SoftCircle(
                diameter: 280,
                color: TogetherColors.accent.withValues(
                  alpha: isDark ? 0.14 : 0.2,
                ),
              ),
            ),
            Positioned(
              bottom: -120,
              left: 40,
              child: _SoftCircle(
                diameter: 220,
                color: TogetherColors.primary.withValues(
                  alpha: isDark ? 0.14 : 0.18,
                ),
              ),
            ),
          ],
          child,
        ],
      ),
    );
  }
}

/// A circle that fades out towards its edge.
///
/// A radial gradient gives the same soft look as a blur, without the cost of
/// a BackdropFilter (important on phones with little memory).
class _SoftCircle extends StatelessWidget {
  const _SoftCircle({required this.diameter, required this.color});

  final double diameter;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}
