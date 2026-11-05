import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class TogetherPrimaryButton extends StatelessWidget {
  const TogetherPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final child = FilledButton(
      onPressed: isLoading ? null : onPressed,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        child: isLoading
            ? const SizedBox(
                key: ValueKey('loading'),
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Row(
                key: const ValueKey('label'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18),
                    const SizedBox(width: 8),
                  ],
                  Text(label),
                ],
              ),
      ),
    );

    return expand ? SizedBox(width: double.infinity, child: child) : child;
  }
}

class TogetherSecondaryButton extends StatelessWidget {
  const TogetherSecondaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.expand = true,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final child = OutlinedButton(
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 18), const SizedBox(width: 8)],
          Text(label),
        ],
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: child) : child;
  }
}

class TogetherTextField extends StatefulWidget {
  const TogetherTextField({
    required this.controller,
    required this.label,
    this.hint,
    this.prefixIcon,
    this.keyboardType,
    this.textInputAction,
    this.isPassword = false,
    this.validator,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool isPassword;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onSubmitted;

  @override
  State<TogetherTextField> createState() => _TogetherTextFieldState();
}

class _TogetherTextFieldState extends State<TogetherTextField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: widget.isPassword && _obscure,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      validator: widget.validator,
      onFieldSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        prefixIcon: widget.prefixIcon == null ? null : Icon(widget.prefixIcon),
        suffixIcon: widget.isPassword
            ? IconButton(
                tooltip: _obscure ? 'Show password' : 'Hide password',
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              )
            : null,
      ),
    );
  }
}

class TogetherAvatar extends StatelessWidget {
  const TogetherAvatar({
    this.imageUrl,
    this.fallback = '♡',
    this.radius = 22,
    this.isOnline,
    super.key,
  });

  final String? imageUrl;
  final String fallback;
  final double radius;
  final bool? isOnline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;

    return SizedBox(
      width: radius * 2 + 5,
      height: radius * 2 + 5,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            radius: radius,
            backgroundColor: TogetherColors.primary.withValues(alpha: 0.14),
            backgroundImage: hasImage ? NetworkImage(imageUrl!) : null,
            child: hasImage
                ? null
                : Text(
                    fallback,
                    style: TextStyle(
                      color: TogetherColors.primary,
                      fontSize: radius * 0.85,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          if (isOnline != null)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: isOnline!
                      ? TogetherColors.online
                      : TogetherColors.muted,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class TogetherOnlineIndicator extends StatelessWidget {
  const TogetherOnlineIndicator({
    required this.label,
    required this.isOnline,
    this.compact = false,
    super.key,
  });

  final String label;
  final bool isOnline;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: isOnline ? TogetherColors.online : TogetherColors.muted,
            shape: BoxShape.circle,
          ),
        ),
        if (!compact) ...[
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ],
    );
  }
}

class TogetherFeatureCard extends StatelessWidget {
  const TogetherFeatureCard({
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.accent = TogetherColors.primary,
    super.key,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: title,
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 94),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.dividerColor.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: accent, size: 22),
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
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

enum TogetherMessageStatus { sending, sent, delivered, read, failed }

class TogetherMessageStatusIcon extends StatelessWidget {
  const TogetherMessageStatusIcon({required this.status, super.key});

  final TogetherMessageStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (status) {
      TogetherMessageStatus.sending => (
        Icons.schedule_rounded,
        TogetherColors.muted,
      ),
      TogetherMessageStatus.sent => (Icons.done_rounded, TogetherColors.muted),
      TogetherMessageStatus.delivered => (
        Icons.done_all_rounded,
        TogetherColors.muted,
      ),
      TogetherMessageStatus.read => (
        Icons.done_all_rounded,
        TogetherColors.primary,
      ),
      TogetherMessageStatus.failed => (
        Icons.error_outline_rounded,
        TogetherColors.error,
      ),
    };
    return Icon(icon, size: 14, color: color);
  }
}

class TogetherLocationStatusCard extends StatelessWidget {
  const TogetherLocationStatusCard({
    required this.status,
    required this.updatedLabel,
    this.accuracyLabel,
    super.key,
  });

  final String status;
  final String updatedLabel;
  final String? accuracyLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLive = status == 'LIVE';
    final color = isLive
        ? TogetherColors.online
        : status == 'STALE'
        ? TogetherColors.warning
        : TogetherColors.muted;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.location_on_rounded, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(updatedLabel, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          if (accuracyLabel != null)
            Text(accuracyLabel!, style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }
}
