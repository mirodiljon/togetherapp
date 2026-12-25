import 'package:flutter/material.dart';

import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import '../theme/together_typography.dart';
import '../../pairing_screen.dart';

class EmptyStateWidget extends StatelessWidget {
  const EmptyStateWidget({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.icon,
    this.showGlass = true,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? icon;
  final bool showGlass;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget content = Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            const SizedBox(height: 40),
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: TogetherColors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(TogetherGlass.radiusLarge),
                border: Border.all(
                  color: TogetherColors.primary.withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Center(child: icon),
            ),
            const SizedBox(height: 24),
          ],
          Text(
            title,
            style: TogetherTypography.headlineSmall.copyWith(
              color: isDark ? TogetherColors.darkText : TogetherColors.lightText,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 12),
            Text(
              subtitle!,
              style: TogetherTypography.bodyMedium.copyWith(
                color: isDark
                    ? TogetherColors.darkTextSecondary
                    : TogetherColors.lightTextSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 28),
            SizedBox(
              width: 220,
              height: 48,
              child: TogetherGlass.adaptive(
                context: context,
                blur: TogetherGlass.blurLight,
                opacity: TogetherGlass.opacityMedium,
                radius: TogetherGlass.radiusMedium,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onAction,
                    borderRadius: BorderRadius.circular(TogetherGlass.radiusMedium),
                    splashColor: TogetherColors.accent.withValues(alpha: 0.12),
                    highlightColor: TogetherColors.accent.withValues(alpha: 0.08),
                    child: Center(
                      child: DefaultTextStyle.merge(
                        style: TogetherTypography.labelLarge.copyWith(
                          color: TogetherColors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                        child: Text(actionLabel!),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    if (showGlass) {
      return TogetherGlass.adaptive(
        context: context,
        blur: TogetherGlass.blurLight,
        opacity: TogetherGlass.opacityMedium,
        radius: TogetherGlass.radiusXLarge,
        padding: const EdgeInsets.all(24),
        child: content,
      );
    }

    return content;
  }
}

class UnpairedEmptyState extends StatelessWidget {
  const UnpairedEmptyState({
    super.key,
    this.onPair,
  });

  final VoidCallback? onPair;

  @override
  Widget build(BuildContext context) {
    return EmptyStateWidget(
      title: 'Juft bo‘lmagansiz',
      subtitle: 'Do‘stingiz bilan birgalikda vaqt o‘tkazish uchun juftingizni ulang.',
      icon: const _PairingIcon(),
      actionLabel: 'Juftingizni ulang',
      onAction: onPair ?? () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const PairingScreen()),
        );
      },
    );
  }
}

class _PairingIcon extends StatelessWidget {
  const _PairingIcon();

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        const Positioned(
          left: 14,
          child: Icon(Icons.person_outline, size: 34, color: TogetherColors.primary),
        ),
        const Positioned(
          right: 14,
          child: Icon(Icons.person_outline, size: 34, color: TogetherColors.primary),
        ),
        const Icon(Icons.favorite, size: 28, color: TogetherColors.accent),
      ],
    );
  }
}

class NotificationsEmptyState extends StatelessWidget {
  const NotificationsEmptyState({
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return EmptyStateWidget(
      title: 'Bildirishnolar yo‘q',
      subtitle: 'Yangi bildirishlar yoq. Juftingizning faoliyatini kuzatib boring.',
      icon: const Icon(Icons.notifications_outlined, size: 40, color: TogetherColors.primary),
    );
  }
}

