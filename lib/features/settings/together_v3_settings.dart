import 'package:flutter/material.dart';

import '../../core/app_version.dart';
import '../../core/features.dart';
import '../../core/locale_controller.dart';
import '../../core/localization.dart';
import '../../core/phone.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_glass.dart';
import '../../core/theme/together_typography.dart';
import '../../core/widgets/glass_card.dart';
import 'privacy_policy_screen.dart';
import '../notifications/closed_news_card.dart';

class SettingsV3Screen extends StatelessWidget {
  const SettingsV3Screen({
    super.key,
    required this.themeController,
    required this.localeController,
    required this.features,
    required this.isPaired,
    this.pairEnded = false,
    required this.onLocation,
    required this.onPairing,
    required this.onDisconnect,
    required this.onPassword,
    required this.onAppLock,
    required this.onSignOut,
  });

  final ThemeController themeController;
  final LocaleController localeController;
  final FeaturesController features;
  final bool isPaired;
  final bool pairEnded;
  final VoidCallback onLocation;
  final VoidCallback onPairing;
  final VoidCallback onDisconnect;
  final VoidCallback onPassword;
  final VoidCallback onAppLock;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, uz: 'Sozlamalar', en: 'Settings')),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListenableBuilder(
              listenable: Listenable.merge([
                themeController,
                localeController,
                features,
              ]),
              builder: (context, _) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  ..._language(context),
                  ..._appearance(context),
                  ..._colors(context),
                  ..._features(context),
                  ..._privacy(context),
                  ..._account(context),
                  Text(
                    tr(
                      context,
                      uz: 'Together. Faqat ikkingiz uchun.',
                      en: 'Together. Just for you two.',
                    ),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      context,
                      uz: 'Versiya $appVersion',
                      en: 'Version $appVersion',
                    ),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _section(String title, IconData icon, List<Widget> items) => [
    _SettingsSection(title: title, icon: icon),
    GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 70),
            item,
          ],
        ],
      ),
    ),
    const SizedBox(height: 24),
  ];

  List<Widget> _language(BuildContext context) {
    final chosen = localeController.locale?.languageCode;
    return _section(
      tr(context, uz: 'Til', en: 'Language'),
      Icons.translate_rounded,
      [
        _ChoiceItem(
          icon: Icons.phone_android_rounded,
          title: tr(context, uz: 'Telefon tili', en: 'Phone language'),
          isSelected: chosen == null,
          onTap: () => localeController.setLocale(null),
        ),
        _ChoiceItem(
          icon: Icons.language_rounded,
          title: 'O‘zbekcha',
          isSelected: chosen == 'uz',
          onTap: () => localeController.setLocale(const Locale('uz')),
        ),
        _ChoiceItem(
          icon: Icons.language_rounded,
          title: 'English',
          isSelected: chosen == 'en',
          onTap: () => localeController.setLocale(const Locale('en')),
        ),
      ],
    );
  }

  List<Widget> _appearance(BuildContext context) {
    final mode = themeController.mode;
    return _section(
      tr(context, uz: 'Ko‘rinish', en: 'Appearance'),
      Icons.palette_outlined,
      [
        _ChoiceItem(
          icon: Icons.brightness_auto_outlined,
          title: tr(context, uz: 'Telefondagidek', en: 'Same as the phone'),
          isSelected: mode == ThemeModeOption.system,
          onTap: () => themeController.setThemeMode(ThemeModeOption.system),
        ),
        _ChoiceItem(
          icon: Icons.light_mode_outlined,
          title: tr(context, uz: 'Yorug‘', en: 'Light'),
          isSelected: mode == ThemeModeOption.light,
          onTap: () => themeController.setThemeMode(ThemeModeOption.light),
        ),
        _ChoiceItem(
          icon: Icons.dark_mode_outlined,
          title: tr(context, uz: 'Tungi', en: 'Dark'),
          isSelected: mode == ThemeModeOption.dark,
          onTap: () => themeController.setThemeMode(ThemeModeOption.dark),
        ),
      ],
    );
  }

  List<Widget> _colors(BuildContext context) => _section(
    tr(context, uz: 'Rang', en: 'Colour'),
    Icons.color_lens_outlined,
    [
      _AccentRow(
        selected: themeController.accent,
        onPick: themeController.setAccent,
      ),
    ],
  );

  List<Widget> _features(BuildContext context) {
    return [
      ..._section(
        tr(context, uz: 'Imkoniyatlar', en: 'Features'),
        Icons.toggle_on_outlined,
        [
          for (final feature in _switchable)
            if (feature.fitsHere)
              _FeatureItem(features: features, feature: feature),
          if (features.isActive(AppFeature.homeWidget)) ...[
            _FeatureItem(
              features: features,
              feature: AppFeature.homeWidgetPhoto,
            ),
            if (isPaired)
              _SettingsItem(
                icon: Icons.add_to_home_screen_rounded,
                title: tr(
                  context,
                  uz: 'Vidjetni bosh ekranga qo‘yish',
                  en: 'Put the widget on the home screen',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pinWidget(context),
              ),
          ],
        ],
      )..removeLast(),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
        child: Text(
          tr(
            context,
            uz:
                'O‘chirgich faqat shu telefonga ta’sir qiladi. Saqlangan '
                'narsalar o‘chmaydi, qayta yoqsangiz joyida turadi.',
            en:
                'A switch only affects this phone. Nothing saved is deleted: '
                'it is there again when you switch it back on.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ];
  }

  Future<void> _pinWidget(BuildContext context) async {
    if (await Phone.pinWidget() || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr(
            context,
            uz:
                'Bosh ekranning bo‘sh joyini bosib turing, Vidjetlarni oching '
                'va Togetherni tanlang.',
            en:
                'Press and hold an empty spot on the home screen, open Widgets '
                'and choose Together.',
          ),
        ),
      ),
    );
  }

  static const _switchable = [
    AppFeature.dailyQuestion,
    AppFeature.importantDates,
    AppFeature.thinkingOfYou,
    AppFeature.wishList,
    AppFeature.voiceMessages,
    AppFeature.arrivalNotice,
    AppFeature.stories,
    AppFeature.audioCall,
    AppFeature.closedNotifications,
    AppFeature.homeWidget,
    AppFeature.glassBar,
  ];

  List<Widget> _privacy(BuildContext context) {
    return _section(
      tr(context, uz: 'Maxfiylik', en: 'Privacy'),
      Icons.lock_outline_rounded,
      [
        if (isPaired)
          _SettingsItem(
            icon: Icons.location_on_outlined,
            title: tr(context, uz: 'Joylashuvni ulashish', en: 'Location'),
            subtitle: tr(
              context,
              uz:
                  'O‘zingiz yoqasiz va istalgan payt o‘chirasiz. Yoqilganda '
                  'doimiy bildirishnoma turadi.',
              en:
                  'You turn it on, and off at any time. While it is on, a '
                  'notification stays visible.',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: onLocation,
          ),
        _SettingsItem(
          icon: Icons.visibility_outlined,
          title: tr(
            context,
            uz: 'Ma’lumotlaringizni kim ko‘radi',
            en: 'Who sees your data',
          ),
          subtitle: tr(
            context,
            uz:
                'Suhbat, xotira va kundalik yozuvlarini faqat siz va juftingiz '
                'ochadi. Shaxsiy qaydlaringizni juftingiz ham ko‘rmaydi.',
            en:
                'Only you and your partner open the chat, memories and diary. '
                'Your private notes are not shown to your partner.',
          ),
        ),
        _SettingsItem(
          icon: Icons.notifications_none_rounded,
          title: tr(context, uz: 'Bildirishnomalar', en: 'Notifications'),
          subtitle: features.isActive(AppFeature.closedNotifications)
              ? tr(
                  context,
                  uz:
                      'Ilova yopiq paytda ham keladi. Unda faqat nechta '
                      'yangilik borligi yoziladi, xabar matni ko‘rinmaydi.',
                  en:
                      'They arrive while the app is closed too. They only say '
                      'how much is new, never what a message says.',
                )
              : tr(
                  context,
                  uz:
                      'Yangi xabar va kundalik yozuvlari ilova ichida '
                      'ko‘rinadi. Ilova yopiq paytda bildirishnoma kelmaydi.',
                  en:
                      'New messages and diary entries show inside the app. '
                      'Nothing arrives while the app is closed.',
                ),
        ),
        _SettingsItem(
          icon: Icons.lock_person_outlined,
          title: tr(context, uz: 'Ilova qulfi', en: 'App lock'),
          subtitle: tr(
            context,
            uz: 'Together’ni PIN yoki barmoq izi bilan oching.',
            en: 'Open Together with a PIN or fingerprint.',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onAppLock,
        ),
        _SettingsItem(
          icon: Icons.privacy_tip_outlined,
          title: tr(context, uz: 'Maxfiylik siyosati', en: 'Privacy policy'),
          subtitle: tr(
            context,
            uz: 'Qanday ma’lumot yig‘iladi va u qanday himoyalanadi.',
            en: 'What is collected and how it is kept safe.',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const PrivacyPolicyScreen(),
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _account(BuildContext context) {
    return _section(
      tr(context, uz: 'Hisob', en: 'Account'),
      Icons.person_outline_rounded,
      [
        if (isPaired)
          _SettingsItem(
            icon: Icons.heart_broken_outlined,
            title: tr(context, uz: 'Juftlikni uzish', en: 'End the pair'),
            subtitle: tr(
              context,
              uz: 'Ikkovingiz ham tasdiqlashingiz kerak.',
              en: 'Both of you have to approve.',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: onDisconnect,
          )
        else if (pairEnded)
          _SettingsItem(
            icon: Icons.heart_broken_outlined,
            title: tr(
              context,
              uz: 'Eski juftlikni yopish',
              en: 'Close the old pair',
            ),
            subtitle: tr(
              context,
              uz: 'Yangi juftlik shundan keyin ochiladi.',
              en: 'You can start a new pair after that.',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: onPairing,
          )
        else
          _SettingsItem(
            icon: Icons.favorite_outline_rounded,
            title: tr(
              context,
              uz: 'Juftingizni ulash',
              en: 'Connect a partner',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: onPairing,
          ),
        _SettingsItem(
          icon: Icons.lock_outline_rounded,
          title: tr(context, uz: 'Parolni o‘zgartirish', en: 'Change password'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onPassword,
        ),
        _SettingsItem(
          icon: Icons.logout_rounded,
          title: tr(context, uz: 'Hisobdan chiqish', en: 'Sign out'),
          onTap: onSignOut,
        ),
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              gradient: TogetherColors.primaryGradient,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: TogetherTypography.titleSmall.copyWith(
              color: isDark
                  ? TogetherColors.darkText
                  : TogetherColors.lightText,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsItem extends StatelessWidget {
  const _SettingsItem({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark
        ? TogetherColors.darkText
        : TogetherColors.lightText;
    final secondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;
    final effectiveIconColor = TogetherColors.primary;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: effectiveIconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
            ),
            child: Icon(icon, size: 20, color: effectiveIconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TogetherTypography.titleSmall.copyWith(
                    color: textColor,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TogetherTypography.bodySmall.copyWith(
                      color: secondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );

    if (onTap == null) {
      return content;
    }

    return Semantics(
      button: true,
      label: title,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          splashColor: TogetherColors.primary.withValues(alpha: 0.08),
          highlightColor: TogetherColors.primary.withValues(alpha: 0.05),
          child: content,
        ),
      ),
    );
  }
}

class _FeatureItem extends StatelessWidget {
  const _FeatureItem({required this.features, required this.feature});

  final FeaturesController features;
  final AppFeature feature;

  @override
  Widget build(BuildContext context) {
    final available = features.isAvailable(feature);
    final (icon, title, about) = _describe(context);
    return MergeSemantics(
      child: _SettingsItem(
        icon: icon,
        title: title,
        subtitle: available
            ? about
            : tr(
                context,
                uz: 'Serverda hali yoqilmagan.',
                en: 'Not switched on at the server yet.',
              ),
        trailing: Switch(
          value: available && features.isOn(feature),
          onChanged: available
              ? (value) => feature == AppFeature.closedNotifications
                    ? switchClosedNotifications(context, features, on: value)
                    : features.setOn(feature, value)
              : null,
        ),
      ),
    );
  }

  (IconData, String, String) _describe(
    BuildContext context,
  ) => switch (feature) {
    AppFeature.dailyQuestion => (
      Icons.question_answer_outlined,
      tr(context, uz: 'Kun savoli', en: 'Question of the day'),
      tr(
        context,
        uz:
            'Har kuni bitta savol. Javoblar ikkovingiz ham yozgach '
            'ochiladi.',
        en:
            'One question a day. The answers open once both of you have '
            'written.',
      ),
    ),
    AppFeature.importantDates => (
      Icons.event_outlined,
      tr(context, uz: 'Muhim sanalar', en: 'Our dates'),
      tr(
        context,
        uz: 'Tug‘ilgan kun va yillikkacha necha kun qolganini ko‘rsatadi.',
        en: 'Shows how many days are left to birthdays and anniversaries.',
      ),
    ),
    AppFeature.thinkingOfYou => (
      Icons.favorite_border_rounded,
      tr(context, uz: 'Seni o‘yladim', en: 'Thinking of you'),
      tr(
        context,
        uz:
            'Bir bosishda juftingizning telefoni titraydi. '
            'O‘chirsangiz, undan kelgani ham ko‘rinmaydi.',
        en:
            'One tap makes your partner’s phone vibrate. Switched off, '
            'theirs don’t show here either.',
      ),
    ),
    AppFeature.wishList => (
      Icons.auto_awesome_outlined,
      tr(context, uz: 'Orzular ro‘yxati', en: 'Wish list'),
      tr(
        context,
        uz: 'Birga qilmoqchi bo‘lgan ishlaringiz. Bajarilganini belgilaysiz.',
        en: 'What you want to do together. Tick what came true.',
      ),
    ),
    AppFeature.voiceMessages => (
      Icons.mic_none_rounded,
      tr(context, uz: 'Ovozli xabar', en: 'Voice messages'),
      tr(
        context,
        uz:
            'Suhbatda ovoz yozish tugmasi. O‘chirsangiz ham, sizga kelgan '
            'ovozli xabarlarni eshitasiz.',
        en:
            'The microphone button in the chat. Voice messages you receive '
            'still play when this is off.',
      ),
    ),
    AppFeature.arrivalNotice => (
      Icons.pin_drop_outlined,
      tr(context, uz: 'Yetib keldi', en: 'Arrival notice'),
      tr(
        context,
        uz:
            'O‘zingiz belgilagan joyga (uy, ish) juftingiz yetganda bildiradi. '
            'Joylar faqat shu telefonda qoladi, ilova ochiq paytda ishlaydi.',
        en:
            'Tells you when your partner reaches a place you set (home, work). '
            'The places stay on this phone and it works while the app is open.',
      ),
    ),
    AppFeature.stories => (
      Icons.auto_stories_outlined,
      tr(context, uz: 'Storis', en: 'Stories'),
      tr(
        context,
        uz:
            'Rasm yoki bir-ikki og‘iz so‘zni faqat juftingizga ko‘rsatasiz. '
            '24 soatdan keyin o‘zi yo‘qoladi.',
        en:
            'Share a photo or a few words with your partner alone. '
            'It disappears on its own after 24 hours.',
      ),
    ),
    AppFeature.audioCall => (
      Icons.call_outlined,
      tr(context, uz: 'Audio qo‘ng‘iroq', en: 'Audio call'),
      tr(
        context,
        uz:
            'Suhbatdan juftingizga ovozli qo‘ng‘iroq qilasiz. Ovoz to‘g‘ridan '
            'to‘g‘ri ikki telefon orasida yuradi, ikkala ilova ochiq bo‘lishi '
            'kerak.',
        en:
            'Call your partner by voice from the chat. The sound goes straight '
            'between the two phones, and both apps need to be open.',
      ),
    ),
    AppFeature.closedNotifications => (
      Icons.notifications_active_outlined,
      tr(
        context,
        uz: 'Ilova yopiq paytda bildirishnoma',
        en: 'Notifications while the app is closed',
      ),
      tr(
        context,
        uz:
            'Yangiliklarni telefon taxminan har 15 daqiqada tekshiradi, '
            'uzoq tegilmasa kamroq. Muhim sanani bir kun oldin va o‘sha '
            'kuni eslatadi.',
        en:
            'The phone looks for news about every 15 minutes, less often '
            'when it lies untouched. It also reminds you of a date the day '
            'before and on the day.',
      ),
    ),
    AppFeature.homeWidget => (
      Icons.widgets_outlined,
      tr(context, uz: 'Bosh ekran vidjeti', en: 'Home screen widget'),
      tr(
        context,
        uz: 'Necha kundan beri birga ekaningizni ko‘rsatadi.',
        en: 'Shows how many days you have been together.',
      ),
    ),
    AppFeature.homeWidgetPhoto => (
      Icons.photo_outlined,
      tr(context, uz: 'Vidjetda surat', en: 'Photo on the widget'),
      tr(
        context,
        uz:
            'Oxirgi xotirangiz surati. Uni telefonni qo‘liga olgan har kim '
            'ko‘ra oladi.',
        en: 'Your latest memory. Anyone who picks up the phone can see it.',
      ),
    ),
    AppFeature.glassBar => (
      Icons.blur_on_rounded,
      tr(context, uz: 'Shisha panel', en: 'Glass bar'),
      tr(
        context,
        uz:
            'Pastki panel ostidagi sahifa shishadan qaragandek ko‘rinib '
            'turadi. O‘chirsangiz, panel oddiy bo‘ladi.',
        en:
            'The page under the bottom bar shows through like glass. '
            'Switched off, the bar is plain.',
      ),
    ),
  };
}

class _ChoiceItem extends StatelessWidget {
  const _ChoiceItem({
    required this.icon,
    required this.title,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark
        ? TogetherColors.darkText
        : TogetherColors.lightText;
    final borderColor = isDark
        ? TogetherColors.darkBorderStrong
        : TogetherColors.lightBorderStrong;

    return Semantics(
      button: true,
      selected: isSelected,
      label: title,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          splashColor: TogetherColors.primary.withValues(alpha: 0.08),
          highlightColor: TogetherColors.primary.withValues(alpha: 0.05),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: TogetherColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(
                      TogetherGlass.radiusSmall,
                    ),
                  ),
                  child: Icon(icon, size: 20, color: TogetherColors.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    title,
                    style: TogetherTypography.titleSmall.copyWith(
                      color: textColor,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected
                        ? TogetherColors.primary
                        : Colors.transparent,
                    border: Border.all(
                      color: isSelected ? TogetherColors.primary : borderColor,
                      width: 2,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row of colour swatches. Tapping one changes the app's accent at once.
class _AccentRow extends StatelessWidget {
  const _AccentRow({required this.selected, required this.onPick});

  final AccentOption selected;
  final ValueChanged<AccentOption> onPick;

  String _label(BuildContext context, AccentOption accent) => switch (accent) {
    AccentOption.lavanda => tr(context, uz: 'Lavanda', en: 'Lavender'),
    AccentOption.atirgul => tr(context, uz: 'Atirgul', en: 'Rose'),
    AccentOption.dengiz => tr(context, uz: 'Dengiz', en: 'Ocean'),
    AccentOption.ormon => tr(context, uz: 'O‘rmon', en: 'Forest'),
    AccentOption.quyosh => tr(context, uz: 'Quyosh', en: 'Sun'),
    AccentOption.marjon => tr(context, uz: 'Marjon', en: 'Coral'),
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      child: Wrap(
        spacing: 18,
        runSpacing: 14,
        children: [
          for (final accent in AccentOption.values)
            Semantics(
              label: _label(context, accent),
              selected: accent == selected,
              button: true,
              child: Tooltip(
                message: _label(context, accent),
                child: InkWell(
                  onTap: () => onPick(accent),
                  customBorder: const CircleBorder(),
                  child: _Swatch(
                    color: accent.seed,
                    chosen: accent == selected,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.chosen});

  final Color color;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final onColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: chosen ? color : Colors.transparent,
          width: 2,
        ),
        boxShadow: [
          if (chosen)
            BoxShadow(
              color: color.withValues(alpha: 0.5),
              blurRadius: 10,
              spreadRadius: 1,
            ),
        ],
      ),
      child: chosen
          ? Icon(Icons.check_rounded, size: 22, color: onColor)
          : null,
    );
  }
}
