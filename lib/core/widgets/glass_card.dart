import 'package:flutter/material.dart';
import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import '../theme/together_motion.dart';
import '../theme/together_typography.dart';

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.blur = TogetherGlass.blurLight,
    this.opacity = TogetherGlass.opacityMedium,
    this.radius = TogetherGlass.radiusMedium,
    this.shadowsLight,
    this.shadowsDark,
    this.borderColorLight,
    this.borderColorDark,
    this.onTap,
    this.enableFeedback = true,
    this.pressedScale = TogetherMotion.pressScale,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blur;
  final double opacity;
  final double radius;
  final List<BoxShadow>? shadowsLight;
  final List<BoxShadow>? shadowsDark;
  final Color? borderColorLight;
  final Color? borderColorDark;
  final VoidCallback? onTap;
  final bool enableFeedback;
  final double pressedScale;

  @override
  Widget build(BuildContext context) {
    final content = TogetherGlass.adaptive(
      context: context,
      blur: blur,
      opacity: opacity,
      radius: radius,
      shadowsLight: shadowsLight,
      shadowsDark: shadowsDark,
      borderColorLight: borderColorLight,
      borderColorDark: borderColorDark,
      padding: padding,
      child: child,
    );

    if (onTap == null) {
      return Container(margin: margin, child: content);
    }

    return _PressableCard(
      margin: margin,
      scale: pressedScale,
      enabled: enableFeedback,
      onTap: onTap,
      child: content,
    );
  }
}

class _PressableCard extends StatefulWidget {
  const _PressableCard({
    required this.child,
    required this.onTap,
    this.margin,
    this.scale = TogetherMotion.pressScale,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? margin;
  final double scale;
  final bool enabled;

  @override
  State<_PressableCard> createState() => _PressableCardState();
}

class _PressableCardState extends State<_PressableCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: TogetherMotion.fastMedium,
      lowerBound: 0.0,
      upperBound: 1.0,
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: widget.scale,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: TogetherMotion.emphasized,
    ));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails _) {
    if (!widget.enabled) return;
    _controller.forward();
  }

  void _handleTapUp(TapUpDetails _) {
    if (!widget.enabled) return;
    _controller.reverse();
    widget.onTap?.call();
  }

  void _handleTapCancel() {
    if (!widget.enabled) return;
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: widget.margin,
      child: GestureDetector(
        onTapDown: _handleTapDown,
        onTapUp: _handleTapUp,
        onTapCancel: _handleTapCancel,
        child: AnimatedBuilder(
          animation: _scaleAnimation,
          builder: (context, child) => Transform.scale(
            scale: _scaleAnimation.value,
            child: child,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class GlassCardSection extends StatelessWidget {
  const GlassCardSection({
    super.key,
    required this.children,
    this.padding,
    this.spacing = 12,
    this.blur = TogetherGlass.blurLight,
    this.opacity = TogetherGlass.opacityMedium,
    this.radius = TogetherGlass.radiusMedium,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final double spacing;
  final double blur;
  final double opacity;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return TogetherGlass.adaptive(
      context: context,
      blur: blur,
      opacity: opacity,
      radius: radius,
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: children
            .expand((widget) => [widget, SizedBox(height: spacing)])
            .take(children.length * 2 - 1)
            .toList(),
      ),
    );
  }
}

class GlassCardWithHeader extends StatelessWidget {
  const GlassCardWithHeader({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.action,
    this.padding = const EdgeInsets.all(16),
    this.spacing = 12,
    this.blur = TogetherGlass.blurLight,
    this.opacity = TogetherGlass.opacityMedium,
    this.radius = TogetherGlass.radiusMedium,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? action;
  final EdgeInsetsGeometry padding;
  final double spacing;
  final double blur;
  final double opacity;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return TogetherGlass.adaptive(
      context: context,
      blur: blur,
      opacity: opacity,
      radius: radius,
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TogetherTypography.titleMedium.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TogetherTypography.bodySmall.copyWith(
                          color: textColorSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ?action,
            ],
          ),
          SizedBox(height: spacing),
          child,
        ],
      ),
    );
  }
}
