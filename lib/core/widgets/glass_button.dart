import 'package:flutter/material.dart';
import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import '../theme/together_motion.dart';
import '../theme/together_typography.dart';

class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.variant = GlassButtonVariant.primary,
    this.size = GlassButtonSize.medium,
    this.isLoading = false,
    this.isDisabled = false,
    this.icon,
    this.iconAlignment = IconAlignment.start,
    this.expanded = false,
    this.borderRadius,
    this.padding,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final GlassButtonVariant variant;
  final GlassButtonSize size;
  final bool isLoading;
  final bool isDisabled;
  final Widget? icon;
  final IconAlignment iconAlignment;
  final bool expanded;
  final double? borderRadius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disabled = isDisabled || isLoading || onPressed == null;
    final effectivePadding = padding ??
        _getDefaultPadding(size);
    final effectiveRadius = borderRadius ??
        _getDefaultRadius(size);

    Widget buttonChild = _buildChild(context, disabled);
    buttonChild = AnimatedSwitcher(
      duration: TogetherMotion.fast,
      child: buttonChild,
    );

    final button = _buildButton(
      context,
      disabled,
      effectivePadding,
      effectiveRadius,
      buttonChild,
    );

    if (expanded) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }

  Widget _buildChild(BuildContext context, bool disabled) {
    if (isLoading) {
      return SizedBox(
        width: _getLoaderSize(size),
        height: _getLoaderSize(size),
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(
            _getLoaderColor(context, disabled),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null && iconAlignment == IconAlignment.start) ...[
          icon!,
          const SizedBox(width: 8),
        ],
        Flexible(child: child),
        if (icon != null && iconAlignment == IconAlignment.end) ...[
          const SizedBox(width: 8),
          icon!,
        ],
      ],
    );
  }

  Widget _buildButton(
    BuildContext context,
    bool disabled,
    EdgeInsetsGeometry padding,
    double radius,
    Widget child,
  ) {
    switch (variant) {
      case GlassButtonVariant.primary:
        return _PrimaryGlassButton(
          onPressed: disabled ? null : onPressed,
          padding: padding,
          radius: radius,
          child: child,
        );
      case GlassButtonVariant.secondary:
        return _SecondaryGlassButton(
          onPressed: disabled ? null : onPressed,
          padding: padding,
          radius: radius,
          child: child,
        );
      case GlassButtonVariant.tertiary:
        return _TertiaryGlassButton(
          onPressed: disabled ? null : onPressed,
          padding: padding,
          radius: radius,
          child: child,
        );
      case GlassButtonVariant.ghost:
        return _GhostGlassButton(
          onPressed: disabled ? null : onPressed,
          padding: padding,
          radius: radius,
          child: child,
        );
      case GlassButtonVariant.destructive:
        return _DestructiveGlassButton(
          onPressed: disabled ? null : onPressed,
          padding: padding,
          radius: radius,
          child: child,
        );
    }
  }

  EdgeInsetsGeometry _getDefaultPadding(GlassButtonSize size) {
    switch (size) {
      case GlassButtonSize.small:
        return const EdgeInsets.symmetric(horizontal: 16, vertical: 10);
      case GlassButtonSize.medium:
        return const EdgeInsets.symmetric(horizontal: 24, vertical: 14);
      case GlassButtonSize.large:
        return const EdgeInsets.symmetric(horizontal: 32, vertical: 18);
    }
  }

  double _getDefaultRadius(GlassButtonSize size) {
    switch (size) {
      case GlassButtonSize.small:
        return TogetherGlass.radiusSmall;
      case GlassButtonSize.medium:
        return TogetherGlass.radiusMedium;
      case GlassButtonSize.large:
        return TogetherGlass.radiusLarge;
    }
  }

  double _getLoaderSize(GlassButtonSize size) {
    switch (size) {
      case GlassButtonSize.small:
        return 16;
      case GlassButtonSize.medium:
        return 20;
      case GlassButtonSize.large:
        return 24;
    }
  }

  Color _getLoaderColor(BuildContext context, bool disabled) {
    if (disabled) {
      return (Theme.of(context).brightness == Brightness.dark)
          ? TogetherColors.darkTextSecondary
          : TogetherColors.lightTextSecondary;
    }
    switch (variant) {
      case GlassButtonVariant.primary:
      case GlassButtonVariant.destructive:
        return Colors.white;
      case GlassButtonVariant.secondary:
      case GlassButtonVariant.tertiary:
      case GlassButtonVariant.ghost:
        return TogetherColors.primary;
    }
  }
}

class _PrimaryGlassButton extends StatelessWidget {
  const _PrimaryGlassButton({
    required this.onPressed,
    required this.child,
    required this.padding,
    required this.radius,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return _GlassButtonBase(
      onPressed: onPressed,
      padding: padding,
      radius: radius,
      gradient: TogetherColors.primaryGradient,
      foregroundColor: Colors.white,
      child: child,
    );
  }
}

class _SecondaryGlassButton extends StatelessWidget {
  const _SecondaryGlassButton({
    required this.onPressed,
    required this.child,
    required this.padding,
    required this.radius,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TogetherGlass.adaptive(
      context: context,
      blur: TogetherGlass.blurLight,
      opacity: TogetherGlass.opacityMedium,
      radius: radius,
      borderColorLight: TogetherColors.lightBorderStrong,
      borderColorDark: TogetherColors.darkBorderStrong,
      padding: padding,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(radius),
          splashColor: TogetherColors.primary.withValues(alpha: 0.12),
          highlightColor: TogetherColors.primary.withValues(alpha: 0.08),
          child: Padding(
            padding: padding,
            child: DefaultTextStyle.merge(
              style: TogetherTypography.labelLarge.copyWith(
                color: TogetherColors.primary,
                fontWeight: FontWeight.w600,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _TertiaryGlassButton extends StatelessWidget {
  const _TertiaryGlassButton({
    required this.onPressed,
    required this.child,
    required this.padding,
    required this.radius,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TogetherGlass.adaptive(
      context: context,
      blur: TogetherGlass.blurSubtle,
      opacity: TogetherGlass.opacityLight,
      radius: radius,
      padding: padding,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(radius),
          splashColor: TogetherColors.primary.withValues(alpha: 0.12),
          highlightColor: TogetherColors.primary.withValues(alpha: 0.08),
          child: Padding(
            padding: padding,
            child: DefaultTextStyle.merge(
              style: TogetherTypography.labelLarge.copyWith(
                color: isDark ? TogetherColors.darkText : TogetherColors.lightText,
                fontWeight: FontWeight.w500,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _GhostGlassButton extends StatelessWidget {
  const _GhostGlassButton({
    required this.onPressed,
    required this.child,
    required this.padding,
    required this.radius,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(radius),
        splashColor: TogetherColors.primary.withValues(alpha: 0.12),
        highlightColor: TogetherColors.primary.withValues(alpha: 0.08),
        child: Padding(
          padding: padding,
          child: DefaultTextStyle.merge(
            style: TogetherTypography.labelMedium.copyWith(
              color: TogetherColors.primary,
              fontWeight: FontWeight.w500,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _DestructiveGlassButton extends StatelessWidget {
  const _DestructiveGlassButton({
    required this.onPressed,
    required this.child,
    required this.padding,
    required this.radius,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    const gradient = LinearGradient(
      colors: [Color(0xFFEF4444), Color(0xFFF87171)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
    return _GlassButtonBase(
      onPressed: onPressed,
      padding: padding,
      radius: radius,
      gradient: gradient,
      foregroundColor: Colors.white,
      child: child,
    );
  }
}

class _GlassButtonBase extends StatefulWidget {
  const _GlassButtonBase({
    required this.onPressed,
    required this.child,
    required this.padding,
    required this.radius,
    required this.gradient,
    required this.foregroundColor,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Gradient gradient;
  final Color foregroundColor;

  @override
  State<_GlassButtonBase> createState() => _GlassButtonBaseState();
}

class _GlassButtonBaseState extends State<_GlassButtonBase>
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
      end: TogetherMotion.pressScale,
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
    if (widget.onPressed != null) _controller.forward();
  }

  void _handleTapUp(TapUpDetails _) {
    if (widget.onPressed != null) {
      _controller.reverse();
      widget.onPressed!();
    }
  }

  void _handleTapCancel() {
    if (widget.onPressed != null) _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _handleTapDown,
      onTapUp: _handleTapUp,
      onTapCancel: _handleTapCancel,
      child: AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) => Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        ),
        child: Container(
          padding: widget.padding,
          decoration: BoxDecoration(
            gradient: widget.gradient,
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: [
              BoxShadow(
                color: widget.gradient.colors.first.withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: DefaultTextStyle.merge(
            style: TogetherTypography.labelLarge.copyWith(
              color: widget.foregroundColor,
              fontWeight: FontWeight.w600,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

enum GlassButtonVariant { primary, secondary, tertiary, ghost, destructive }
enum GlassButtonSize { small, medium, large }
enum IconAlignment { start, end }

class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.onPressed,
    required this.icon,
    this.variant = GlassIconButtonVariant.standard,
    this.size = GlassIconButtonSize.medium,
    this.isLoading = false,
    this.isDisabled = false,
    this.tooltip,
    this.semanticLabel,
    this.padding,
  });

  final VoidCallback? onPressed;
  final Widget icon;
  final GlassIconButtonVariant variant;
  final GlassIconButtonSize size;
  final bool isLoading;
  final bool isDisabled;
  final String? tooltip;
  final String? semanticLabel;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disabled = isDisabled || isLoading || onPressed == null;
    final effectivePadding = padding ?? _getDefaultPadding(size);
    final effectiveRadius = _getDefaultRadius(size);
    final iconSize = _getIconSize(size);

    Widget buttonChild = isLoading
        ? SizedBox(
            width: iconSize,
            height: iconSize,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(
                _getColor(context, disabled),
              ),
            ),
          )
        : IconTheme(
            data: IconThemeData(
              size: iconSize,
              color: _getColor(context, disabled),
            ),
            child: icon,
          );

    final button = _buildButton(
      context,
      disabled,
      effectivePadding,
      effectiveRadius,
      buttonChild,
    );

    if (tooltip != null) {
      return Tooltip(
        message: tooltip!,
        child: Semantics(
          label: semanticLabel ?? tooltip,
          button: true,
          enabled: !disabled,
          child: button,
        ),
      );
    }
    return Semantics(
      label: semanticLabel,
      button: true,
      enabled: !disabled,
      child: button,
    );
  }

  EdgeInsetsGeometry _getDefaultPadding(GlassIconButtonSize size) {
    switch (size) {
      case GlassIconButtonSize.small:
        return const EdgeInsets.all(8);
      case GlassIconButtonSize.medium:
        return const EdgeInsets.all(12);
      case GlassIconButtonSize.large:
        return const EdgeInsets.all(16);
    }
  }

  double _getDefaultRadius(GlassIconButtonSize size) {
    switch (size) {
      case GlassIconButtonSize.small:
        return TogetherGlass.radiusSmall;
      case GlassIconButtonSize.medium:
        return TogetherGlass.radiusMedium;
      case GlassIconButtonSize.large:
        return TogetherGlass.radiusLarge;
    }
  }

  double _getIconSize(GlassIconButtonSize size) {
    switch (size) {
      case GlassIconButtonSize.small:
        return 18;
      case GlassIconButtonSize.medium:
        return 22;
      case GlassIconButtonSize.large:
        return 26;
    }
  }

  Color _getColor(BuildContext context, bool disabled) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (disabled) {
      return isDark
          ? TogetherColors.darkTextSecondary.withValues(alpha: 0.5)
          : TogetherColors.lightTextSecondary.withValues(alpha: 0.5);
    }
    switch (variant) {
      case GlassIconButtonVariant.standard:
        return isDark ? TogetherColors.darkText : TogetherColors.lightText;
      case GlassIconButtonVariant.primary:
        return TogetherColors.primary;
      case GlassIconButtonVariant.destructive:
        return TogetherColors.error;
    }
  }

  Widget _buildButton(
    BuildContext context,
    bool disabled,
    EdgeInsetsGeometry padding,
    double radius,
    Widget child,
  ) {
    if (variant == GlassIconButtonVariant.standard) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: disabled ? null : onPressed,
          borderRadius: BorderRadius.circular(radius),
          splashColor: TogetherColors.primary.withValues(alpha: 0.12),
          highlightColor: TogetherColors.primary.withValues(alpha: 0.08),
          child: Padding(padding: padding, child: child),
        ),
      );
    }

    return TogetherGlass.adaptive(
      context: context,
      blur: TogetherGlass.blurLight,
      opacity: disabled ? TogetherGlass.opacityLight : TogetherGlass.opacityMedium,
      radius: radius,
      borderColorLight: TogetherColors.lightBorder,
      borderColorDark: TogetherColors.darkBorder,
      padding: padding,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: disabled ? null : onPressed,
          borderRadius: BorderRadius.circular(radius),
          splashColor: TogetherColors.primary.withValues(alpha: 0.12),
          highlightColor: TogetherColors.primary.withValues(alpha: 0.08),
          child: child,
        ),
      ),
    );
  }
}

enum GlassIconButtonVariant { standard, primary, destructive }
enum GlassIconButtonSize { small, medium, large }




