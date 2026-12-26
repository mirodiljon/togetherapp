import 'package:flutter/material.dart';

import '../theme/together_colors.dart';
import '../theme/together_motion.dart';
import '../theme/together_typography.dart';

class AnimatedCounter extends StatelessWidget {
  const AnimatedCounter({
    super.key,
    required this.value,
    this.style,
    this.duration,
    this.prefix,
    this.suffix,
  });

  final int value;
  final TextStyle? style;
  final Duration? duration;
  final String? prefix;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    final TextStyle effectiveStyle =
        style ??
        TogetherTypography.titleLarge.copyWith(color: TogetherColors.primary);
    final Duration effectiveDuration = duration ?? TogetherMotion.medium;

    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: effectiveDuration,
      builder: (context, animatedValue, child) {
        return Text(
          '${prefix ?? ''}$animatedValue${suffix ?? ''}',
          style: effectiveStyle,
        );
      },
    );
  }
}
