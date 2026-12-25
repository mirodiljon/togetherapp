import 'package:flutter/material.dart';

import 'core/localization.dart';
import 'core/responsive_layout.dart';
import 'core/theme/together_colors.dart';
import 'core/theme/together_glass.dart';
import 'core/theme/together_motion.dart';
import 'core/theme/together_typography.dart';
import 'core/widgets/glass_button.dart';
import 'core/widgets/glass_card.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    required this.onCreateAccount,
    required this.onLogIn,
    this.locale = const Locale('uz'),
    this.onLocaleChanged,
    super.key,
  });

  final VoidCallback onCreateAccount;
  final VoidCallback onLogIn;
  final Locale locale;
  final ValueChanged<Locale>? onLocaleChanged;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = TogetherMotion.createController(
      vsync: this,
      duration: TogetherMotion.mediumSlow,
    );
    _fade = CurvedAnimation(
      parent: _controller,
      curve: TogetherMotion.standard,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _controller, curve: TogetherMotion.decelerated),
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
    final logoSize = context.isMobile ? 120.0 : (context.isTablet ? 160.0 : 200.0);

    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          gradient: isDark ? TogetherColors.darkGradient : TogetherColors.lightGradient,
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                context.responsivePadding,
                20,
                context.responsivePadding,
                context.responsivePadding,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 390),
                child: FadeTransition(
                  opacity: _fade,
                  child: SlideTransition(
                    position: _slide,
                    child: GlassCard(
                      blur: TogetherGlass.blurStrong,
                      opacity: isDark
                          ? TogetherGlass.opacityMedium
                          : TogetherGlass.opacityStrong,
                      radius: TogetherGlass.radiusXLarge,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Align(
                            alignment: Alignment.centerRight,
                            child: DropdownButton<String>(
                              value: widget.locale.languageCode,
                              underline: const SizedBox.shrink(),
                              items: const [
                                DropdownMenuItem(value: 'uz', child: Text('O’zbekcha')),
                                DropdownMenuItem(value: 'en', child: Text('English')),
                              ],
                              onChanged: (code) {
                                if (code != null) {
                                  widget.onLocaleChanged?.call(Locale(code));
                                }
                              },
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: TogetherColors.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Icon(
                              Icons.favorite_rounded,
                              color: TogetherColors.primary,
                              size: 32,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Together',
                            style: TogetherTypography.responsive(
                              context,
                              mobile: TogetherTypography.displaySmall,
                              tablet: TogetherTypography.headlineLarge,
                              desktop: TogetherTypography.displayLarge,
                            ).copyWith(
                              color: TogetherColors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            tr(
                              context,
                              uz: 'Har yerda, doimo birga.',
                              en: 'Together, wherever you are.',
                            ),
                            style: TogetherTypography.titleMedium.copyWith(
                              color: isDark
                                  ? TogetherColors.darkTextSecondary
                                  : TogetherColors.lightTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            width: logoSize,
                            height: logoSize,
                            decoration: BoxDecoration(
                              color: TogetherColors.primary.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(logoSize / 2),
                            ),
                            child: const Icon(
                              Icons.favorite_rounded,
                              color: TogetherColors.primary,
                              size: 48,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            tr(
                              context,
                              uz: 'Faqat ikkingiz uchun yaratilgan makon.',
                              en: 'A private space made just for the two of you.',
                            ),
                            textAlign: TextAlign.center,
                            style: TogetherTypography.bodyMedium.copyWith(
                              color: isDark
                                  ? TogetherColors.darkTextSecondary
                                  : TogetherColors.lightTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 24),
                          GlassButton(
                            variant: GlassButtonVariant.primary,
                            size: GlassButtonSize.large,
                            expanded: true,
                            onPressed: widget.onCreateAccount,
                            child: Text(
                              tr(context, uz: 'Hisob yaratish', en: 'Create account'),
                            ),
                          ),
                          const SizedBox(height: 9),
                          GlassButton(
                            variant: GlassButtonVariant.secondary,
                            size: GlassButtonSize.large,
                            expanded: true,
                            onPressed: widget.onLogIn,
                            child: Text(tr(context, uz: 'Kirish', en: 'Sign in')),
                          ),
                          const SizedBox(height: 18),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
