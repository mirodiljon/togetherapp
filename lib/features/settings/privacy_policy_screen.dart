import 'package:flutter/material.dart';

import '../../core/localization.dart';

/// One section of the policy: a heading and a few short lines.
class _Part {
  const _Part(this.title, this.body);
  final String title;
  final String body;
}

/// What the app collects, where it is kept, who sees it and how it is removed,
/// in plain words. Shown inside the app so it travels with every copy.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final uz = _language(context) == 'uz';
    final parts = uz ? _uz : _en;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          tr(context, uz: 'Maxfiylik siyosati', en: 'Privacy policy'),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
              children: [
                Text(
                  uz
                      ? 'Together ikki kishi uchun. Quyida ilova qanday '
                            'ma’lumot yig‘ishi, uni qayerda saqlashi, kim '
                            'ko‘rishi va qanday o‘chirilishi yozilgan.'
                      : 'Together is for two people. Here is what the app '
                            'collects, where it is kept, who can see it and '
                            'how it is removed.',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 20),
                for (final part in parts) ...[
                  Text(part.title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(
                    part.body,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                  ),
                  const SizedBox(height: 20),
                ],
                Text(
                  uz
                      ? 'Savollaringiz bo‘lsa, ilovadagi aloqa manzili orqali '
                            'yozing.'
                      : 'If you have questions, write to the contact address '
                            'in the app.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _language(BuildContext context) =>
      Localizations.localeOf(context).languageCode;
}

const _uz = [
  _Part(
    'Joylashuv',
    'Joylashuvingiz faqat o‘zingiz yoqqaningizda ulashiladi va buni istalgan '
        'payt to‘xtatasiz. Uni faqat juftingiz ko‘radi. To‘xtatsangiz yoki '
        'juftlik uzilsa, joylashuv darhol yo‘qoladi. Server oxirgi joyni bir '
        'kundan so‘ng o‘zi o‘chiradi, shuning uchun telefon o‘chib qolsa, siz '
        'xaritadan tushib ketasiz.',
  ),
  _Part(
    'Batareya',
    'Joylashuvni ulashganingizda telefoningiz batareyasi foizi ham juftingizga '
        'ko‘rinadi. Bu telefon jim qolganda sababini bilish uchun, kuzatish '
        'uchun emas. Ulashmasangiz, u ham ko‘rinmaydi.',
  ),
  _Part(
    'Xabarlar, rasmlar va ovozli xabarlar',
    'Suhbatdagi yozuvlar, rasmlar va ovozli xabarlar serverda xavfsiz ulanish '
        'orqali saqlanadi va ularni faqat siz va juftingiz ilova orqali '
        'ochadi. Begona odam ularni ocholmaydi. Bir xabarni o‘chirsangiz, u '
        'ikkovingizdan ham o‘chadi va unga biriktirilgan rasm yoki ovoz fayli '
        'ham o‘chadi.',
  ),
  _Part(
    'Kundalik va xotiralar',
    'Kundalik va xotira yozuvlaringizni ham faqat juftlik ichida ko‘rasiz. '
        'Shaxsiy deb belgilagan qaydlaringizni esa juftingiz ham ko‘rmaydi.',
  ),
  _Part(
    'Kim ko‘radi',
    'Ma’lumotlaringizni faqat siz va juftingiz ko‘radi. Biz ularni reklama '
        'uchun ishlatmaymiz va boshqalarga sotmaymiz.',
  ),
  _Part(
    'O‘chirish va nazorat',
    'Har bir xabar, rasm va yozuvni o‘zingiz o‘chira olasiz. Juftlikni uzish '
        'ikkovingizning roziligingiz bilan bo‘ladi; uzilganda suhbat, rasmlar '
        'va xotiralar o‘chadi. Ilovaning o‘zini esa istalgan payt o‘z '
        'telefoningizdan o‘chira olasiz, bu har doim sizning qo‘lingizda.',
  ),
];

const _en = [
  _Part(
    'Location',
    'Your location is shared only when you turn it on, and you can stop it at '
        'any time. Only your partner sees it. When you stop, or the pair ends, '
        'it disappears at once. The server drops your last position by itself '
        'after a day, so a dead phone falls off the map.',
  ),
  _Part(
    'Battery',
    'While you share your location, your battery level shows to your partner '
        'too. It is there so a quiet phone reads as a flat battery, not as '
        'tracking. When you are not sharing, it is not shown.',
  ),
  _Part(
    'Messages, photos and voice messages',
    'Chat messages, photos and voice messages are kept on the server over a '
        'secure connection, and only you and your partner open them through '
        'the app. Nobody else can. Delete a message and it goes from both '
        'sides, along with any photo or voice file attached to it.',
  ),
  _Part(
    'Diary and memories',
    'Diary and memory entries stay within the pair as well. Notes you mark as '
        'private are not shown to your partner.',
  ),
  _Part(
    'Who sees your data',
    'Only you and your partner see your data. We do not use it for ads and we '
        'do not sell it.',
  ),
  _Part(
    'Deleting and control',
    'You can delete any message, photo or entry yourself. Ending the pair '
        'takes both of you agreeing; when it ends, the chat, photos and '
        'memories are removed. You can remove the app itself from your own '
        'phone at any time, which is always your choice.',
  ),
];
