import 'package:flutter/material.dart';

import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import '../theme/together_motion.dart';
import '../theme/together_typography.dart';

class GlassBottomNav extends StatelessWidget {
  const GlassBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.backgroundOpacity = TogetherGlass.opacityStrong,
    this.borderColor,
    this.height = 80,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  });

  final List<GlassBottomNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final double backgroundOpacity;
  final Color? borderColor;
  final double height;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBorderColor =
        borderColor ??
        (isDark ? TogetherColors.darkBorder : TogetherColors.lightBorder);

    return SafeArea(
      top: false,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(TogetherGlass.radiusXLarge),
        ),
        child: Container(
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            color: isDark
                ? TogetherColors.darkSurface.withValues(
                    alpha: backgroundOpacity,
                  )
                : TogetherColors.lightSurface.withValues(
                    alpha: backgroundOpacity,
                  ),
            border: Border(
              top: BorderSide(color: effectiveBorderColor, width: 1),
            ),
            boxShadow: isDark
                ? TogetherGlass.shadowDarkMedium
                : TogetherGlass.shadowMedium,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(items.length, (index) {
              final item = items[index];
              final isSelected = index == currentIndex;
              return _GlassBottomNavItem(
                item: item,
                isSelected: isSelected,
                onTap: () => onTap(index),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class GlassBottomNavItem {
  const GlassBottomNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.tooltip,
    this.badgeCount,
    this.showBadge = false,
  });

  final Widget icon;
  final Widget activeIcon;
  final String label;
  final String? tooltip;
  final int? badgeCount;
  final bool showBadge;
}

class _GlassBottomNavItem extends StatefulWidget {
  const _GlassBottomNavItem({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  final GlassBottomNavItem item;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  State<_GlassBottomNavItem> createState() => _GlassBottomNavItemState();
}

class _GlassBottomNavItemState extends State<_GlassBottomNavItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _indicatorAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: TogetherMotion.mediumSlow,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _controller, curve: TogetherMotion.emphasized),
    );
    _indicatorAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: TogetherMotion.decelerated),
    );

    if (widget.isSelected) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant _GlassBottomNavItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected != oldWidget.isSelected) {
      if (widget.isSelected) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColorSecondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;

    return Expanded(
      child: Semantics(
        label: widget.item.label,
        selected: widget.isSelected,
        button: true,
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedBuilder(
            animation: Listenable.merge([_scaleAnimation, _indicatorAnimation]),
            builder: (context, _) {
              final scale = widget.isSelected ? _scaleAnimation.value : 1.0;
              final indicatorOpacity = widget.isSelected
                  ? _indicatorAnimation.value
                  : 0.0;

              return Transform.scale(
                scale: scale,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.topRight,
                      children: [
                        AnimatedSwitcher(
                          duration: TogetherMotion.fastMedium,
                          transitionBuilder: (child, animation) =>
                              ScaleTransition(
                                scale: animation,
                                child: FadeTransition(
                                  opacity: animation,
                                  child: child,
                                ),
                              ),
                          child: widget.isSelected
                              ? widget.item.activeIcon
                              : widget.item.icon,
                        ),
                        if (widget.item.showBadge &&
                            (widget.item.badgeCount ?? 0) > 0)
                          Positioned(
                            top: -4,
                            right: -4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: TogetherColors.error,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isDark
                                      ? TogetherColors.darkBackground
                                      : TogetherColors.lightBackground,
                                  width: 2,
                                ),
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 18,
                                minHeight: 18,
                              ),
                              child: Center(
                                child: Text(
                                  widget.item.badgeCount! > 99
                                      ? '99+'
                                      : widget.item.badgeCount.toString(),
                                  style: TogetherTypography.labelSmall.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.item.label,
                      style: TogetherTypography.labelSmall.copyWith(
                        color: widget.isSelected
                            ? TogetherColors.primary
                            : textColorSecondary,
                        fontWeight: widget.isSelected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    AnimatedContainer(
                      duration: TogetherMotion.fastMedium,
                      curve: TogetherMotion.emphasized,
                      height: 3,
                      width: indicatorOpacity > 0 ? 24 : 0,
                      decoration: BoxDecoration(
                        color: TogetherColors.primary.withValues(
                          alpha: indicatorOpacity,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class GlassBottomNavItemBuilder {
  static GlassBottomNavItem create({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    String? tooltip,
    int? badgeCount,
    bool showBadge = false,
    double iconSize = 24,
    Color? color,
  }) {
    return GlassBottomNavItem(
      icon: Icon(icon, size: iconSize),
      activeIcon: Icon(activeIcon, size: iconSize, color: color),
      label: label,
      tooltip: tooltip,
      badgeCount: badgeCount,
      showBadge: showBadge,
    );
  }
}
