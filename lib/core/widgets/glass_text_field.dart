import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import '../theme/together_typography.dart';

class GlassTextField extends StatelessWidget {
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
    this.autofocus = false,
    this.autofillHints,
    this.textCapitalization = TextCapitalization.none,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.inputFormatters,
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
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final TextCapitalization textCapitalization;
  final bool autocorrect;
  final bool enableSuggestions;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;
    final line = isDark
        ? TogetherColors.darkBorderStrong
        : TogetherColors.lightBorderStrong;

    OutlineInputBorder border(Color color, [double width = 1]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      obscureText: obscureText,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      onTap: onTap,
      validator: validator,
      maxLines: maxLines,
      maxLength: maxLength,
      enabled: enabled,
      readOnly: readOnly,
      autofocus: autofocus,
      autofillHints: autofillHints,
      textCapitalization: textCapitalization,
      autocorrect: autocorrect,
      enableSuggestions: enableSuggestions,
      style: TogetherTypography.bodyLarge.copyWith(color: text),
      cursorColor: TogetherColors.primary,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helperText,
        helperMaxLines: 2,
        errorText: errorText,
        errorMaxLines: 3,
        prefixIcon: prefixIcon == null
            ? null
            : IconTheme(
                data: IconThemeData(color: secondary, size: 22),
                child: prefixIcon!,
              ),
        suffixIcon: suffixIcon,
        labelStyle: TogetherTypography.bodyMedium.copyWith(color: secondary),
        hintStyle: TogetherTypography.bodyMedium.copyWith(
          color: secondary.withValues(alpha: 0.7),
        ),
        helperStyle: TogetherTypography.bodySmall.copyWith(color: secondary),
        errorStyle: TogetherTypography.bodySmall.copyWith(
          color: TogetherColors.error,
        ),
        counterStyle: TogetherTypography.bodySmall.copyWith(color: secondary),
        filled: true,
        fillColor: isDark
            ? TogetherColors.darkSurface
            : TogetherColors.lightSurface,
        contentPadding: const EdgeInsets.all(16),
        border: border(line),
        enabledBorder: border(line),
        focusedBorder: border(TogetherColors.primary, 2),
        errorBorder: border(TogetherColors.error),
        focusedErrorBorder: border(TogetherColors.error, 2),
        disabledBorder: border(line.withValues(alpha: 0.5)),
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
            color:
                (isDark
                        ? TogetherColors.darkTextSecondary
                        : TogetherColors.lightTextSecondary)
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
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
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
