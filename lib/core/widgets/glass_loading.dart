import 'dart:ui';

import 'package:flutter/material.dart';
import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import '../theme/together_typography.dart';

class GlassLoadingIndicator extends StatefulWidget {
  const GlassLoadingIndicator({
    super.key,
    this.size = 24,
    this.strokeWidth = 3,
    this.color,
    this.backgroundColor,
  });

  final double size;
  final double strokeWidth;
  final Color? color;
  final Color? backgroundColor;

  @override
  State<GlassLoadingIndicator> createState() => _GlassLoadingIndicatorState();
}

class _GlassLoadingIndicatorState extends State<GlassLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveColor = widget.color ??
        (isDark ? TogetherColors.primary : TogetherColors.primary);
    final effectiveBackgroundColor = widget.backgroundColor ??
        (isDark
            ? TogetherColors.darkBorder.withValues(alpha: 0.3)
            : TogetherColors.lightBorder.withValues(alpha: 0.3));

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Transform.rotate(
        angle: _controller.value * 2 * 3.14159,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(
            painter: _CircularProgressPainter(
              progress: _controller.value,
              strokeWidth: widget.strokeWidth,
              color: effectiveColor,
              backgroundColor: effectiveBackgroundColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _CircularProgressPainter extends CustomPainter {
  const _CircularProgressPainter({
    required this.progress,
    required this.strokeWidth,
    required this.color,
    required this.backgroundColor,
  });

  final double progress;
  final double strokeWidth;
  final Color color;
  final Color backgroundColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // Background circle
    final backgroundPaint = Paint()
      ..color = backgroundColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, backgroundPaint);

    // Progress arc
    final progressPaint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const startAngle = -3.14159 / 2; // -90 degrees (top)
    final sweepAngle = 2 * 3.14159 * 0.75; // 270 degrees

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return oldDelegate is _CircularProgressPainter && oldDelegate.progress != progress;
  }
}

class GlassLoadingOverlay extends StatelessWidget {
  const GlassLoadingOverlay({
    super.key,
    this.message,
    this.subMessage,
    this.showBackground = true,
    this.blur = TogetherGlass.blurLight,
    this.opacity = TogetherGlass.opacityStrong,
  });

  final String? message;
  final String? subMessage;
  final bool showBackground;
  final double blur;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foregroundColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return Stack(
      children: [
        if (showBackground)
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: Container(
                color: isDark
                    ? TogetherColors.darkBackground.withValues(alpha: opacity)
                    : TogetherColors.lightBackground.withValues(alpha: opacity),
              ),
            ),
          ),
        Center(
          child: TogetherGlass.adaptive(
            context: context,
            blur: TogetherGlass.blurStrong,
            opacity: TogetherGlass.opacityStrong,
            radius: TogetherGlass.radiusLarge,
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const GlassLoadingIndicator(size: 40, strokeWidth: 3.5),
                if (message != null) ...[
                  const SizedBox(height: 20),
                  Text(
                    message!,
                    style: TogetherTypography.titleMedium.copyWith(
                      color: foregroundColor,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (subMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    subMessage!,
                    style: TogetherTypography.bodyMedium.copyWith(
                      color: textColorSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class GlassSkeletonLoader extends StatefulWidget {
  const GlassSkeletonLoader({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = TogetherGlass.radiusSmall,
    this.baseColor,
    this.highlightColor,
    this.duration = const Duration(milliseconds: 1200),
  });

  final double width;
  final double height;
  final double borderRadius;
  final Color? baseColor;
  final Color? highlightColor;
  final Duration duration;

  @override
  State<GlassSkeletonLoader> createState() => _GlassSkeletonLoaderState();
}

class _GlassSkeletonLoaderState extends State<GlassSkeletonLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = widget.baseColor ??
        (isDark
            ? TogetherColors.darkBorder.withValues(alpha: 0.5)
            : TogetherColors.lightBorder.withValues(alpha: 0.5));
    final highlightColor = widget.highlightColor ??
        (isDark
            ? TogetherColors.darkBorder.withValues(alpha: 0.2)
            : TogetherColors.lightBorder.withValues(alpha: 0.2));

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          gradient: LinearGradient(
            begin: Alignment(-1.0 + 2.0 * _controller.value, 0),
            end: Alignment(1.0 + 2.0 * _controller.value, 0),
            colors: [baseColor, highlightColor, baseColor],
            stops: const [0.0, 0.5, 1.0],
          ),
        ),
      ),
    );
  }
}

class GlassShimmer extends StatelessWidget {
  const GlassShimmer({
    super.key,
    required this.child,
    this.baseColor,
    this.highlightColor,
    this.duration = const Duration(milliseconds: 1200),
  });

  final Widget child;
  final Color? baseColor;
  final Color? highlightColor;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBaseColor = baseColor ??
        (isDark
            ? TogetherColors.darkBorder.withValues(alpha: 0.5)
            : TogetherColors.lightBorder.withValues(alpha: 0.5));
    final effectiveHighlightColor = highlightColor ??
        (isDark
            ? TogetherColors.darkBorder.withValues(alpha: 0.2)
            : TogetherColors.lightBorder.withValues(alpha: 0.2));

    return _ShimmerWidget(
      duration: duration,
      baseColor: effectiveBaseColor,
      highlightColor: effectiveHighlightColor,
      child: child,
    );
  }
}

class _ShimmerWidget extends StatefulWidget {
  const _ShimmerWidget({
    required this.child,
    required this.duration,
    required this.baseColor,
    required this.highlightColor,
  });

  final Widget child;
  final Duration duration;
  final Color baseColor;
  final Color highlightColor;

  @override
  State<_ShimmerWidget> createState() => _ShimmerWidgetState();
}

class _ShimmerWidgetState extends State<_ShimmerWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => ShaderMask(
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment(-1.0 + 2.0 * _controller.value, 0),
          end: Alignment(1.0 + 2.0 * _controller.value, 0),
          colors: [widget.baseColor, widget.highlightColor, widget.baseColor],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(bounds),
        blendMode: BlendMode.srcATop,
        child: widget.child,
      ),
    );
  }
}

