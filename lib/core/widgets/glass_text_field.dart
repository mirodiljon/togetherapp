import 'package:flutter/material.dart';
import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import '../theme/together_typography.dart';

class GlassTextField extends StatefulWidget {
  const GlassTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.hint,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.validator,
    this.maxLines = 1,
    this.maxLength,
    this.enabled = true,
    this.readOnly = false,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.enableSuggestions = true,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? hint;
  final String? helperText;
  final String? errorText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final bool obscureText;
  final TextInputType keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final FormFieldValidator<String>? validator;
  final int maxLines;
  final int? maxLength;
  final bool enabled;
  final bool readOnly;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final bool autocorrect;
  final bool enableSuggestions;

  @override
  State<GlassTextField> createState() => _GlassTextFieldState();
}

class _GlassTextFieldState extends State<GlassTextField>
    with SingleTickerProviderStateMixin {
  late final FocusNode _internalFocusNode;
  late final AnimationController _controller;
  late final Animation<double> _borderAnimation;
  late final Animation<double> _glowAnimation;
  FocusNode get _effectiveFocusNode => widget.focusNode ?? _internalFocusNode;
  bool _hasFocus = false;

  @override
  void initState() {
    super.initState();
    _internalFocusNode = FocusNode();
    _internalFocusNode.addListener(_handleFocusChange);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _borderAnimation = Tween<double>(begin: 1.0, end: 2.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _glowAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _internalFocusNode.removeListener(_handleFocusChange);
    _internalFocusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!mounted) return;
    setState(() => _hasFocus = _effectiveFocusNode.hasFocus);
    if (_hasFocus) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final borderColor = hasError
        ? TogetherColors.error
        : _hasFocus
            ? TogetherColors.primary
            : (isDark ? TogetherColors.darkBorder : TogetherColors.lightBorder);
    final borderWidth = hasError || _hasFocus ? 2.0 : 1.0;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => TogetherGlass.adaptive(
        context: context,
        blur: TogetherGlass.blurSubtle,
        opacity: _hasFocus ? TogetherGlass.opacityStrong : TogetherGlass.opacityMedium,
        radius: TogetherGlass.radiusSmall,
        borderColorLight: hasError
            ? TogetherColors.error
            : _hasFocus
                ? TogetherColors.primary
                : TogetherColors.lightBorder,
        borderColorDark: hasError
            ? TogetherColors.error
            : _hasFocus
                ? TogetherColors.primary
                : TogetherColors.darkBorder,
        padding: EdgeInsets.zero,
        child: TextFormField(
          controller: widget.controller,
          focusNode: _effectiveFocusNode,
          obscureText: widget.obscureText,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          onChanged: widget.onChanged,
          onFieldSubmitted: widget.onSubmitted,
          onTap: widget.onTap,
          validator: widget.validator,
          maxLines: widget.maxLines,
          maxLength: widget.maxLength,
          enabled: widget.enabled,
          readOnly: widget.readOnly,
          autofillHints: widget.autofillHints,
          textCapitalization: widget.textCapitalization,
          autocorrect: widget.autocorrect,
          enableSuggestions: widget.enableSuggestions,
          style: TogetherTypography.bodyLarge.copyWith(
            color: isDark ? TogetherColors.darkText : TogetherColors.lightText,
          ),
          cursorColor: TogetherColors.primary,
          cursorWidth: 2,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            helperText: widget.helperText,
            errorText: widget.errorText,
            prefixIcon: widget.prefixIcon != null
                ? IconTheme(
                    data: IconThemeData(
                      color: isDark
                          ? TogetherColors.darkTextSecondary
                          : TogetherColors.lightTextSecondary,
                      size: 22,
                    ),
                    child: widget.prefixIcon!,
                  )
                : null,
            suffixIcon: widget.suffixIcon,
            labelStyle: TogetherTypography.bodyMedium.copyWith(
              color: (isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary)
                  .withValues(alpha: _hasFocus ? 1.0 : 0.7),
            ),
            hintStyle: TogetherTypography.bodyMedium.copyWith(
              color: (isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary)
                  .withValues(alpha: 0.5),
            ),
            helperStyle: TogetherTypography.bodySmall.copyWith(
              color: (isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary)
                  .withValues(alpha: 0.7),
            ),
            errorStyle: TogetherTypography.bodySmall.copyWith(
              color: TogetherColors.error,
            ),
            filled: true,
            fillColor: isDark
                ? TogetherColors.darkSurface.withValues(alpha: _hasFocus ? 0.9 : 0.8)
                : TogetherColors.lightSurface.withValues(alpha: _hasFocus ? 0.9 : 0.8),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
              borderSide: BorderSide(
                color: borderColor,
                width: borderWidth,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
              borderSide: BorderSide(
                color: borderColor,
                width: borderWidth,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
              borderSide: BorderSide(
                color: hasError ? TogetherColors.error : TogetherColors.primary,
                width: 2,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
              borderSide: BorderSide(color: TogetherColors.error, width: 2),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
              borderSide: BorderSide(color: TogetherColors.error, width: 2),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
              borderSide: BorderSide(
                color: (isDark ? TogetherColors.darkBorder : TogetherColors.lightBorder)
                    .withValues(alpha: 0.5),
                width: 1,
              ),
            ),
            counterStyle: TogetherTypography.bodySmall.copyWith(
              color: isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class GlassSearchField extends StatelessWidget {
  const GlassSearchField({
    super.key,
    required this.controller,
    this.hint,
    this.onChanged,
    this.onTap,
    this.onSubmitted,
    this.leadingIcon = const Icon(Icons.search_rounded),
    this.trailingIcon,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final ValueChanged<String>? onSubmitted;
  final Widget? leadingIcon;
  final Widget? trailingIcon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TogetherGlass.adaptive(
      context: context,
      blur: TogetherGlass.blurLight,
      opacity: TogetherGlass.opacityMedium,
      radius: TogetherGlass.radiusLarge,
      borderColorLight: TogetherColors.lightBorder,
      borderColorDark: TogetherColors.darkBorder,
      padding: EdgeInsets.zero,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onTap: onTap,
        onSubmitted: onSubmitted,
        enabled: enabled,
        style: TogetherTypography.bodyLarge.copyWith(
          color: isDark ? TogetherColors.darkText : TogetherColors.lightText,
        ),
        cursorColor: TogetherColors.primary,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TogetherTypography.bodyMedium.copyWith(
            color: (isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary)
                .withValues(alpha: 0.5),
          ),
          prefixIcon: leadingIcon != null
              ? IconTheme(
                  data: IconThemeData(
                    color: isDark
                        ? TogetherColors.darkTextSecondary
                        : TogetherColors.lightTextSecondary,
                    size: 22,
                  ),
                  child: leadingIcon!,
                )
              : null,
          suffixIcon: trailingIcon,
          filled: true,
          fillColor: isDark
              ? TogetherColors.darkSurface.withValues(alpha: 0.8)
              : TogetherColors.lightSurface.withValues(alpha: 0.8),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(TogetherGlass.radiusLarge),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(TogetherGlass.radiusLarge),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(TogetherGlass.radiusLarge),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}
