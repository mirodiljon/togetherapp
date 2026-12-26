import 'package:flutter/material.dart';

import '../localization.dart';
import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import '../theme/together_typography.dart';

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
              color: isDark
                  ? TogetherColors.darkText
                  : TogetherColors.lightText,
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
                opacity: TogetherGlass.opacityMedium,
                radius: TogetherGlass.radiusMedium,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onAction,
                    borderRadius: BorderRadius.circular(
                      TogetherGlass.radiusMedium,
                    ),
                    splashColor: TogetherColors.accent.withValues(alpha: 0.12),
                    highlightColor: TogetherColors.accent.withValues(
                      alpha: 0.08,
                    ),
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
    required this.onPair,
    this.pairEnded = false,
  });

  final VoidCallback onPair;

  /// An ended pair has to be left before a new one.
  final bool pairEnded;

  @override
  Widget build(BuildContext context) {
    if (pairEnded) {
      return EmptyStateWidget(
        title: tr(context, uz: 'Juftlik uzilgan', en: 'The pair has ended'),
        subtitle: tr(
          context,
          uz:
              'Suhbat, xotiralar va kundalik yopilgan. Yangi juftlik uchun '
              'avval eskisini yoping.',
          en:
              'The chat, memories and diary are closed. To start a new pair, '
              'close the old one first.',
        ),
        icon: const Icon(
          Icons.heart_broken_outlined,
          size: 40,
          color: TogetherColors.primary,
        ),
        actionLabel: tr(
          context,
          uz: 'Eskisini yopish',
          en: 'Close the old one',
        ),
        onAction: onPair,
      );
    }
    return EmptyStateWidget(
      title: tr(context, uz: 'Juftingizni ulang', en: 'Connect your partner'),
      subtitle: tr(
        context,
        uz:
            'Suhbat, xotiralar, kundalik va xarita ikkovingiz ulanganingizdan '
            'keyin ochiladi.',
        en:
            'The chat, memories, diary and map open once you two are '
            'connected.',
      ),
      icon: const _PairingIcon(),
      actionLabel: tr(context, uz: 'Ulash', en: 'Connect'),
      onAction: onPair,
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
          child: Icon(
            Icons.person_outline,
            size: 34,
            color: TogetherColors.primary,
          ),
        ),
        const Positioned(
          right: 14,
          child: Icon(
            Icons.person_outline,
            size: 34,
            color: TogetherColors.primary,
          ),
        ),
        const Icon(Icons.favorite, size: 28, color: TogetherColors.accent),
      ],
    );
  }
}
