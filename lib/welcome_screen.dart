import 'package:flutter/material.dart';

import 'core/localization.dart';
import 'core/theme/together_colors.dart';
import 'core/theme/together_motion.dart';
import 'core/theme/together_typography.dart';
import 'core/widgets/glass_button.dart';

/// The first page of somebody who isn't signed in.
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
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = TogetherMotion.createController(
    vsync: this,
    duration: TogetherMotion.mediumSlow,
  )..forward();
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: TogetherMotion.standard,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final quiet = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: isDark
              ? TogetherColors.darkGradient
              : TogetherColors.lightGradient,
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 390),
                child: FadeTransition(
                  opacity: _fade,
                  child: Column(
                    children: [
                      SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 'uz', label: Text('O‘zbekcha')),
                          ButtonSegment(value: 'en', label: Text('English')),
                        ],
                        selected: {widget.locale.languageCode},
                        onSelectionChanged: (choice) =>
                            widget.onLocaleChanged?.call(Locale(choice.single)),
                      ),
                      const SizedBox(height: 32),
                      const _TwoHearts(),
                      const SizedBox(height: 20),
                      Text(
                        'Together',
                        style: TogetherTypography.displaySmall.copyWith(
                          color: TogetherColors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tr(
                          context,
                          uz: 'Faqat ikkingiz uchun yaratilgan makon.',
                          en: 'A private space made just for the two of you.',
                        ),
                        textAlign: TextAlign.center,
                        style: TogetherTypography.titleMedium.copyWith(
                          color: quiet,
                        ),
                      ),
                      const SizedBox(height: 28),
                      _Promise(
                        icon: Icons.chat_bubble_outline_rounded,
                        text: tr(
                          context,
                          uz: 'Suhbat, xotiralar va umumiy kundalik',
                          en: 'Chat, memories and a shared diary',
                        ),
                      ),
                      _Promise(
                        icon: Icons.lock_outline_rounded,
                        text: tr(
                          context,
                          uz: 'Yozganlaringizni faqat ikkingiz ko‘rasiz',
                          en: 'Only the two of you see what you write',
                        ),
                      ),
                      _Promise(
                        icon: Icons.location_on_outlined,
                        text: tr(
                          context,
                          uz: 'Joylashuv faqat o‘zingiz yoqsangiz ko‘rinadi',
                          en: 'Your location shows only when you turn it on',
                        ),
                      ),
                      const SizedBox(height: 28),
                      GlassButton(
                        size: GlassButtonSize.large,
                        expanded: true,
                        onPressed: widget.onCreateAccount,
                        child: Text(
                          tr(
                            context,
                            uz: 'Hisob yaratish',
                            en: 'Create account',
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      GlassButton(
                        variant: GlassButtonVariant.secondary,
                        size: GlassButtonSize.large,
                        expanded: true,
                        onPressed: widget.onLogIn,
                        child: Text(tr(context, uz: 'Kirish', en: 'Sign in')),
                      ),
                    ],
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

class _TwoHearts extends StatelessWidget {
  const _TwoHearts();

  @override
  Widget build(BuildContext context) {
    Widget circle(Color color) => Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.favorite_rounded, color: color, size: 32),
    );
    return ExcludeSemantics(
      child: SizedBox(
        width: 120,
        height: 72,
        child: Stack(
          children: [
            circle(TogetherColors.primary),
            Positioned(right: 0, child: circle(TogetherColors.accent)),
          ],
        ),
      ),
    );
  }
}

class _Promise extends StatelessWidget {
  const _Promise({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 22, color: TogetherColors.primary),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: TogetherTypography.bodyMedium)),
        ],
      ),
    );
  }
}
