import 'package:flutter/material.dart';
import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import '../theme/together_motion.dart';
import '../theme/together_typography.dart';
import 'glass_button.dart';

class GlassDialog extends StatelessWidget {
  const GlassDialog({
    super.key,
    this.title,
    this.content,
    this.actions,
    this.actionAlignment = MainAxisAlignment.end,
    this.shape,
    this.insetPadding,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final MainAxisAlignment actionAlignment;
  final ShapeBorder? shape;
  final EdgeInsets? insetPadding;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foregroundColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: insetPadding ?? const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      clipBehavior: clipBehavior,
      shape: shape,
      child: _GlassDialogContent(
        title: title,
        content: content,
        actions: actions,
        actionAlignment: actionAlignment,
        shape: shape,
      ),
    );
  }

  static Future<T?> show<T>({
    required BuildContext context,
    required Widget title,
    required Widget content,
    List<Widget>? actions,
    MainAxisAlignment actionAlignment = MainAxisAlignment.end,
    bool barrierDismissible = true,
    Color? barrierColor,
    String? barrierLabel,
    bool useRootNavigator = true,
    RouteSettings? routeSettings,
  }) {
    return showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: barrierColor,
      barrierLabel: barrierLabel,
      useRootNavigator: useRootNavigator,
      routeSettings: routeSettings,
      builder: (context) => GlassDialog(
        title: title,
        content: content,
        actions: actions,
        actionAlignment: actionAlignment,
      ),
    );
  }
}

class _GlassDialogContent extends StatefulWidget {
  const _GlassDialogContent({
    this.title,
    this.content,
    this.actions,
    this.actionAlignment = MainAxisAlignment.end,
    this.shape,
  });

  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final MainAxisAlignment actionAlignment;
  final ShapeBorder? shape;

  @override
  State<_GlassDialogContent> createState() => _GlassDialogContentState();
}

class _GlassDialogContentState extends State<_GlassDialogContent>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _opacityAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: TogetherMotion.mediumSlow,
    );
    _scaleAnimation = Tween<double>(begin: 0.9, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: TogetherMotion.decelerated),
    );
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: TogetherMotion.emphasized),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foregroundColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => FadeTransition(
        opacity: _opacityAnimation,
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: TogetherGlass.adaptive(
            context: context,
            blur: TogetherGlass.blurStrong,
            opacity: TogetherGlass.opacityStrong,
            radius: TogetherGlass.radiusXLarge,
            borderColorLight: TogetherColors.lightBorder,
            borderColorDark: TogetherColors.darkBorder,
            shadowsLight: TogetherGlass.shadowStrong,
            shadowsDark: TogetherGlass.shadowDarkMedium,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.title != null) ...[
                  DefaultTextStyle.merge(
                    style: TogetherTypography.titleLarge.copyWith(
                      color: foregroundColor,
                      fontWeight: FontWeight.w700,
                    ),
                    child: widget.title!,
                  ),
                  const SizedBox(height: 16),
                ],
                if (widget.content != null) ...[
                  DefaultTextStyle.merge(
                    style: TogetherTypography.bodyMedium.copyWith(
                      color: textColorSecondary,
                    ),
                    child: widget.content!,
                  ),
                  const SizedBox(height: 24),
                ],
                if (widget.actions != null && widget.actions!.isNotEmpty) ...[
                  Row(
                    mainAxisAlignment: widget.actionAlignment,
                    mainAxisSize: MainAxisSize.min,
                    children: widget.actions!.map((action) {
                      if (action is GlassButton) {
                        return Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: action,
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: action,
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class GlassAlertDialog extends StatelessWidget {
  const GlassAlertDialog({
    super.key,
    required this.title,
    required this.content,
    this.confirmText,
    this.cancelText,
    this.onConfirm,
    this.onCancel,
    this.isDestructive = false,
    this.isLoading = false,
  });

  final String title;
  final String content;
  final String? confirmText;
  final String? cancelText;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;
  final bool isDestructive;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return GlassDialog(
      title: Text(title),
      content: Text(content),
      actions: [
        GlassButton(
          variant: GlassButtonVariant.ghost,
          onPressed: () {
            Navigator.of(context).pop();
            onCancel?.call();
          },
          child: Text(cancelText ?? 'Cancel'),
        ),
        GlassButton(
          variant: isDestructive ? GlassButtonVariant.destructive : GlassButtonVariant.primary,
          isLoading: isLoading,
          onPressed: () {
            Navigator.of(context).pop();
            onConfirm?.call();
          },
          child: Text(confirmText ?? 'Confirm'),
        ),
      ],
    );
  }

  static Future<bool?> show({
    required BuildContext context,
    required String title,
    required String content,
    String? confirmText,
    String? cancelText,
    bool isDestructive = false,
    bool isLoading = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (context) => GlassAlertDialog(
        title: title,
        content: content,
        confirmText: confirmText,
        cancelText: cancelText,
        isDestructive: isDestructive,
        isLoading: isLoading,
        onConfirm: () => Navigator.of(context).pop(true),
        onCancel: () => Navigator.of(context).pop(false),
      ),
    );
  }
}

class GlassBottomSheet extends StatelessWidget {
  const GlassBottomSheet({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.enableDrag = true,
    this.isScrollControlled = true,
    this.shape,
    this.clipBehavior = Clip.antiAlias,
    this.barrierColor,
    this.isDismissible = true,
    this.enableDragHandle = true,
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final bool enableDrag;
  final bool isScrollControlled;
  final ShapeBorder? shape;
  final Clip clipBehavior;
  final Color? barrierColor;
  final bool isDismissible;
  final bool enableDragHandle;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.5,
      minChildSize: 0.25,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => _GlassBottomSheetContent(
        title: title,
        subtitle: subtitle,
        scrollController: scrollController,
        enableDragHandle: enableDragHandle,
        child: child,
      ),
    );
  }

  static Future<T?> show<T>({
    required BuildContext context,
    required Widget child,
    String? title,
    String? subtitle,
    bool isScrollControlled = true,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.5),
      builder: (context) => GlassBottomSheet(
        title: title,
        subtitle: subtitle,
        child: child,
      ),
    );
  }
}

class _GlassBottomSheetContent extends StatelessWidget {
  const _GlassBottomSheetContent({
    required this.child,
    this.title,
    this.subtitle,
    required this.scrollController,
    this.enableDragHandle = true,
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final ScrollController scrollController;
  final bool enableDragHandle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foregroundColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return TogetherGlass.adaptive(
      context: context,
      blur: TogetherGlass.blurStrong,
      opacity: TogetherGlass.opacityStrong,
      radius: TogetherGlass.radiusXLarge,
      borderColorLight: TogetherColors.lightBorder,
      borderColorDark: TogetherColors.darkBorder,
      shadowsLight: TogetherGlass.shadowStrong,
      shadowsDark: TogetherGlass.shadowDarkMedium,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(TogetherGlass.radiusXLarge),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (enableDragHandle) ...[
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: textColorSecondary.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (title != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                child: DefaultTextStyle.merge(
                  style: TogetherTypography.titleLarge.copyWith(
                    color: foregroundColor,
                    fontWeight: FontWeight.w700,
                  ),
                  child: Text(title!),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: DefaultTextStyle.merge(
                    style: TogetherTypography.bodyMedium.copyWith(
                      color: textColorSecondary,
                    ),
                    child: Text(subtitle!),
                  ),
                ),
                const SizedBox(height: 4),
              ],
              const SizedBox(height: 8),
            ],
            Flexible(
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

