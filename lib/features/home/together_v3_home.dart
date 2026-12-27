import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_glass.dart';
import '../../core/theme/together_typography.dart';
import '../../core/widgets/animated_counter.dart';
import '../../core/widgets/couple_avatar_widget.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/person_avatar.dart';

/// The first tab: the two people, and a way into everything they share.
class TogetherV3Home extends StatelessWidget {
  const TogetherV3Home({
    super.key,
    required this.userName,
    required this.userEmoji,
    required this.avatarUrl,
    required this.partnerName,
    required this.partnerEmoji,
    required this.partnerAvatarUrl,
    required this.isPaired,
    this.pairEnded = false,
    required this.partnerOnline,
    required this.togetherDays,
    required this.pairedSince,
    required this.unreadNotifications,
    required this.unreadMessages,
    required this.unreadDiary,
    required this.onRefresh,
    required this.onNotifications,
    required this.onPairing,
    required this.onProfile,
    required this.onSettings,
    required this.onChat,
    required this.onMemories,
    required this.onDiary,
    required this.onNotes,
    required this.onLocation,
    this.stories,
    this.cards = const [],
  });

  final String userName;
  final String userEmoji;
  final String? avatarUrl;
  final String partnerName;
  final String partnerEmoji;
  final String? partnerAvatarUrl;
  final bool isPaired;
  final bool pairEnded;
  final bool partnerOnline;
  final int togetherDays;
  final DateTime? pairedSince;
  final int unreadNotifications;
  final int unreadMessages;
  final int unreadDiary;
  final RefreshCallback onRefresh;
  final VoidCallback onNotifications;
  final VoidCallback onPairing;
  final VoidCallback onProfile;
  final VoidCallback onSettings;
  final VoidCallback onChat;
  final VoidCallback onMemories;
  final VoidCallback onDiary;
  final VoidCallback onNotes;
  final VoidCallback onLocation;

  /// The stories row, or null when stories are off or the server lacks them.
  final Widget? stories;

  /// The optional parts. Each leaves its own space below, or takes none.
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final side = width >= 900
        ? 32.0
        : width >= 600
        ? 24.0
        : 16.0;
    // The bar floats over the end of the page.
    final below = 24 + MediaQuery.paddingOf(context).bottom;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 12, side, 16),
            sliver: SliverToBoxAdapter(
              child: _TopBar(
                userName: userName,
                avatarUrl: avatarUrl,
                unread: unreadNotifications,
                onProfile: onProfile,
                onNotifications: onNotifications,
                onSettings: onSettings,
              ),
            ),
          ),
          if (!isPaired)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 0, side, below),
              sliver: SliverFillRemaining(
                hasScrollBody: false,
                child: UnpairedEmptyState(
                  onPair: onPairing,
                  pairEnded: pairEnded,
                ),
              ),
            )
          else ...[
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 0, side, 12),
              sliver: SliverToBoxAdapter(child: _couple(context)),
            ),
            if (stories case final strip?)
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 12),
                sliver: SliverToBoxAdapter(child: strip),
              ),
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: side),
              sliver: SliverList.list(children: cards),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 0, side, below),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: width >= 900 ? 3 : 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  // Grows with the phone's text size, so nothing is cut off.
                  mainAxisExtent:
                      60 + MediaQuery.textScalerOf(context).scale(66),
                ),
                delegate: SliverChildListDelegate.fixed(_actions(context)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _couple(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final text = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;
    final since = pairedSince;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      radius: TogetherGlass.radiusLarge,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            CoupleAvatarWidget(
              userAvatarUrl: avatarUrl,
              userName: userName,
              partnerAvatarUrl: partnerAvatarUrl,
              partnerName: partnerName,
              partnerOnline: partnerOnline,
              size: 84,
            ),
            const SizedBox(height: 16),
            Text(
              '${_named(userEmoji, userName)} & '
              '${_named(partnerEmoji, partnerName)}',
              textAlign: TextAlign.center,
              style: TogetherTypography.titleMedium.copyWith(
                color: text,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            _OnlineLine(online: partnerOnline, name: partnerName),
            if (togetherDays > 0) ...[
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: [
                  AnimatedCounter(
                    value: togetherDays,
                    style: TogetherTypography.headlineMedium.copyWith(
                      color: TogetherColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    tr(context, uz: 'kun birga', en: 'days together'),
                    style: TogetherTypography.bodyMedium.copyWith(
                      color: secondary,
                    ),
                  ),
                ],
              ),
              if (since != null)
                Text(
                  tr(
                    context,
                    uz: '${DateFormat('dd.MM.yyyy').format(since)} dan beri',
                    en: 'since ${DateFormat('dd.MM.yyyy').format(since)}',
                  ),
                  style: TogetherTypography.labelMedium.copyWith(
                    color: secondary,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  static String _named(String emoji, String name) {
    final mark = emoji.trim();
    return mark.isEmpty ? name : '$mark $name';
  }

  List<Widget> _actions(BuildContext context) => [
    _ActionCard(
      icon: Icons.chat_bubble_rounded,
      title: tr(context, uz: 'Suhbat', en: 'Chat'),
      subtitle: unreadMessages > 0
          ? tr(
              context,
              uz: '$unreadMessages ta yangi xabar',
              en: '$unreadMessages new',
            )
          : tr(context, uz: 'Xabar yozing', en: 'Write a message'),
      highlight: unreadMessages > 0,
      accent: TogetherColors.primary,
      onTap: onChat,
    ),
    _ActionCard(
      icon: Icons.photo_library_rounded,
      title: tr(context, uz: 'Xotiralar', en: 'Memories'),
      subtitle: tr(context, uz: 'Umumiy rasmlar', en: 'Shared photos'),
      accent: TogetherColors.accent,
      onTap: onMemories,
    ),
    _ActionCard(
      icon: Icons.menu_book_rounded,
      title: tr(context, uz: 'Kundalik', en: 'Diary'),
      subtitle: unreadDiary > 0
          ? tr(
              context,
              uz: '$unreadDiary ta yangi yozuv',
              en: '$unreadDiary new',
            )
          : tr(context, uz: 'Ikkovingiz uchun', en: 'For both of you'),
      highlight: unreadDiary > 0,
      accent: TogetherColors.primary,
      onTap: onDiary,
    ),
    _ActionCard(
      icon: Icons.sticky_note_2_rounded,
      title: tr(context, uz: 'Qaydlarim', en: 'My notes'),
      subtitle: tr(context, uz: 'Faqat siz ko‘rasiz', en: 'Only you see them'),
      accent: TogetherColors.success,
      onTap: onNotes,
    ),
    _ActionCard(
      icon: Icons.location_on_rounded,
      title: tr(context, uz: 'Joylashuv', en: 'Location'),
      subtitle: tr(context, uz: 'Faqat rozilik bilan', en: 'Only by consent'),
      accent: TogetherColors.warning,
      onTap: onLocation,
    ),
    _ActionCard(
      icon: Icons.settings_rounded,
      title: tr(context, uz: 'Sozlamalar', en: 'Settings'),
      subtitle: tr(context, uz: 'Til, ko‘rinish', en: 'Language, look'),
      accent: TogetherColors.primary,
      onTap: onSettings,
    ),
  ];
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.userName,
    required this.avatarUrl,
    required this.unread,
    required this.onProfile,
    required this.onNotifications,
    required this.onSettings,
  });

  final String userName;
  final String? avatarUrl;
  final int unread;
  final VoidCallback onProfile;
  final VoidCallback onNotifications;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Tooltip(
          message: tr(context, uz: 'Profilim', en: 'My profile'),
          child: InkResponse(
            onTap: onProfile,
            radius: 28,
            child: PersonAvatar(url: avatarUrl, name: userName, radius: 24),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Together',
                style: TogetherTypography.titleLarge.copyWith(
                  color: isDark
                      ? TogetherColors.darkText
                      : TogetherColors.lightText,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                tr(
                  context,
                  uz: 'Faqat ikkingizning joyingiz',
                  en: 'A place for just you two',
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TogetherTypography.bodySmall.copyWith(
                  color: isDark
                      ? TogetherColors.darkTextSecondary
                      : TogetherColors.lightTextSecondary,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: tr(context, uz: 'Bildirishnomalar', en: 'Notifications'),
          onPressed: onNotifications,
          icon: Badge.count(
            count: unread,
            isLabelVisible: unread > 0,
            child: const Icon(Icons.notifications_outlined),
          ),
        ),
        IconButton(
          tooltip: tr(context, uz: 'Sozlamalar', en: 'Settings'),
          onPressed: onSettings,
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
    );
  }
}

class _OnlineLine extends StatelessWidget {
  const _OnlineLine({required this.online, required this.name});

  final bool online;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        CircleAvatar(
          radius: 4,
          backgroundColor: online
              ? TogetherColors.online
              : TogetherColors.offline,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            online
                ? tr(context, uz: '$name onlayn', en: '$name is online')
                : tr(context, uz: '$name oflayn', en: '$name is offline'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      radius: TogetherGlass.radiusMedium,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const Spacer(),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TogetherTypography.titleMedium.copyWith(
              color: isDark
                  ? TogetherColors.darkText
                  : TogetherColors.lightText,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TogetherTypography.bodySmall.copyWith(
              color: highlight
                  ? TogetherColors.primary
                  : isDark
                  ? TogetherColors.darkTextSecondary
                  : TogetherColors.lightTextSecondary,
              fontWeight: highlight ? FontWeight.w700 : null,
            ),
          ),
        ],
      ),
    );
  }
}
