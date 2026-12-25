import 'package:flutter/material.dart';
import 'dart:ui';
import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import '../theme/together_typography.dart';

class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassAppBar({
    super.key,
    this.title,
    this.leading,
    this.actions,
    this.centerTitle = true,
    this.elevation = 0,
    this.backgroundBlur = TogetherGlass.blurStrong,
    this.backgroundOpacity = TogetherGlass.opacityStrong,
    this.borderColor,
    this.toolbarHeight = 56,
    this.bottom,
    this.automaticallyImplyLeading = true,
    this.titleSpacing,
  });

  final Widget? title;
  final Widget? leading;
  final List<Widget>? actions;
  final bool centerTitle;
  final double elevation;
  final double backgroundBlur;
  final double backgroundOpacity;
  final Color? borderColor;
  final double toolbarHeight;
  final PreferredSizeWidget? bottom;
  final bool automaticallyImplyLeading;
  final double? titleSpacing;

  @override
  Size get preferredSize => Size.fromHeight(toolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBorderColor = borderColor ??
        (isDark ? TogetherColors.darkBorder : TogetherColors.lightBorder);
    final foregroundColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: backgroundBlur,
          sigmaY: backgroundBlur,
        ),
        child: Container(
          height: toolbarHeight + (bottom?.preferredSize.height ?? 0),
          decoration: BoxDecoration(
            color: isDark
                ? TogetherColors.darkSurface.withValues(alpha: backgroundOpacity)
                : TogetherColors.lightSurface.withValues(alpha: backgroundOpacity),
            border: Border(
              bottom: BorderSide(
                color: effectiveBorderColor,
                width: 1,
              ),
            ),
            boxShadow: elevation > 0
                ? (isDark ? TogetherGlass.shadowDarkSubtle : TogetherGlass.shadowSubtle)
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: toolbarHeight,
                child: Stack(
                  children: [
                    if (automaticallyImplyLeading && leading == null)
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        child: Center(
                          child: IconButton(
                            icon: Icon(
                              Icons.arrow_back_ios_new_rounded,
                              color: foregroundColor,
                              size: 22,
                            ),
                            onPressed: () => Navigator.of(context).maybePop(),
                            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                          ),
                        ),
                      ),
                    if (leading != null)
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        child: Center(child: leading!),
                      ),
                    Center(
                      child: DefaultTextStyle.merge(
                        style: TogetherTypography.titleLarge.copyWith(
                          color: foregroundColor,
                          fontWeight: FontWeight.w700,
                        ),
                        child: title ?? const SizedBox.shrink(),
                      ),
                    ),
                    if (actions != null && actions!.isNotEmpty)
                      Positioned(
                        right: 0,
                        top: 0,
                        bottom: 0,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: actions!
                              .map((action) => Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8),
                                    child: Center(child: action),
                                  ))
                              .toList(),
                        ),
                      ),
                  ],
                ),
              ),
              ?bottom,
            ],
          ),
        ),
      ),
    );
  }
}

class GlassSliverAppBar extends StatelessWidget {
  const GlassSliverAppBar({
    super.key,
    this.title,
    this.leading,
    this.actions,
    this.centerTitle = true,
    this.backgroundBlur = TogetherGlass.blurStrong,
    this.backgroundOpacity = TogetherGlass.opacityStrong,
    this.borderColor,
    this.toolbarHeight = 56,
    this.expandedHeight,
    this.flexibleSpace,
    this.pinned = false,
    this.floating = false,
    this.snap = false,
  });

  final Widget? title;
  final Widget? leading;
  final List<Widget>? actions;
  final bool centerTitle;
  final double backgroundBlur;
  final double backgroundOpacity;
  final Color? borderColor;
  final double toolbarHeight;
  final double? expandedHeight;
  final Widget? flexibleSpace;
  final bool pinned;
  final bool floating;
  final bool snap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBorderColor = borderColor ??
        (isDark ? TogetherColors.darkBorder : TogetherColors.lightBorder);
    final foregroundColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;

    return SliverAppBar(
      pinned: pinned,
      floating: floating,
      snap: snap,
      toolbarHeight: toolbarHeight,
      expandedHeight: expandedHeight,
      flexibleSpace: flexibleSpace != null
          ? ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: backgroundBlur,
                  sigmaY: backgroundBlur,
                ),
                child: flexibleSpace!,
              ),
            )
          : null,
      backgroundColor: isDark
          ? TogetherColors.darkSurface.withValues(alpha: backgroundOpacity)
          : TogetherColors.lightSurface.withValues(alpha: backgroundOpacity),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: leading ??
          (automaticallyImplyLeading(context)
              ? IconButton(
                  icon: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: foregroundColor,
                    size: 22,
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                )
              : null),
      title: title != null
          ? DefaultTextStyle.merge(
              style: TogetherTypography.titleLarge.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w700,
              ),
              child: title!,
            )
          : null,
      centerTitle: centerTitle,
      actions: actions,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(
          height: 1,
          color: effectiveBorderColor,
        ),
      ),
    );
  }

  bool automaticallyImplyLeading(BuildContext context) {
    final modalRoute = ModalRoute.of(context);
    return modalRoute?.canPop ?? false;
  }
}
