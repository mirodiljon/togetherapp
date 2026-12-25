import 'package:flutter/material.dart';

abstract final class TogetherMotion {
  // Durations (Apple-inspired)
  static const Duration instant = Duration(milliseconds: 0);
  static const Duration fast = Duration(milliseconds: 100);
  static const Duration fastMedium = Duration(milliseconds: 160);
  static const Duration medium = Duration(milliseconds: 200);
  static const Duration mediumSlow = Duration(milliseconds: 260);
  static const Duration slow = Duration(milliseconds: 300);
  static const Duration slower = Duration(milliseconds: 350);
  static const Duration verySlow = Duration(milliseconds: 500);

  // Curves
  static const Curve standard = Curves.easeInOutCubic;
  static const Curve emphasized = Curves.easeOutCubic;
  static const Curve decelerated = Curves.easeOutQuart;
  static const Curve accelerated = Curves.easeInQuart;
  static const Curve spring = Curves.elasticOut;

  // Button press scale
  static const double pressScale = 0.97;
  static const double pressScaleSmall = 0.985;

  // Animation helpers
  static AnimationController createController({
    required TickerProvider vsync,
    Duration duration = medium,
    double lowerBound = 0.0,
    double upperBound = 1.0,
  }) {
    return AnimationController(
      vsync: vsync,
      duration: duration,
      lowerBound: lowerBound,
      upperBound: upperBound,
    );
  }

  static CurvedAnimation createCurved({
    required Animation<double> parent,
    Curve curve = standard,
    Curve? reverseCurve,
  }) {
    return CurvedAnimation(
      parent: parent,
      curve: curve,
      reverseCurve: reverseCurve ?? curve.flipped,
    );
  }

  // Page transition builders
  static PageRouteBuilder<T> fadeSlideRoute<T>({
    required Widget page,
    Duration duration = mediumSlow,
    Offset beginOffset = const Offset(0, 0.1),
  }) {
    return PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionDuration: duration,
      reverseTransitionDuration: fastMedium,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final fade = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        final slide = Tween<Offset>(begin: beginOffset, end: Offset.zero)
            .animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutQuart),
            );
        return FadeTransition(
          opacity: fade,
          child: SlideTransition(position: slide, child: child),
        );
      },
    );
  }

  static PageRouteBuilder<T> fadeScaleRoute<T>({
    required Widget page,
    Duration duration = mediumSlow,
  }) {
    return PageRouteBuilder<T>(
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionDuration: duration,
      reverseTransitionDuration: fastMedium,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final scale = Tween<double>(begin: 0.95, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutQuart),
        );
        final fade = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: fade,
          child: ScaleTransition(scale: scale, child: child),
        );
      },
    );
  }

  // Respect reduced motion
  static bool shouldReduceMotion(BuildContext context) {
    return MediaQuery.of(context).disableAnimations;
  }

  static Duration getDuration(BuildContext context, Duration normal) {
    return shouldReduceMotion(context) ? Duration.zero : normal;
  }
}
