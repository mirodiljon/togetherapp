import 'package:flutter/material.dart';

import '../../core/theme/together_colors.dart';
import '../../core/theme/together_glass.dart';
import '../../core/theme/together_motion.dart';
import '../../core/theme/together_typography.dart';
import '../../core/widgets/animated_counter.dart';
import '../../core/widgets/couple_avatar_widget.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/gradient_background.dart';
import '../../core/widgets/loading_skeleton.dart';

class TogetherV3Home extends StatelessWidget {
  const TogetherV3Home({
    super.key,
    required this.isDarkMode,
    required this.onDarkModeChanged,
    required this.onNotificationTap,
    required this.onPairingTap,
    required this.onProfileTap,
    required this.onChatTap,
    required this.onMemoriesTap,
    required this.onDiaryTap,
    required this.onNotesTap,
    required this.onLocationTap,
    required this.onSettingsTap,
    required this.isLoading,
    required this.error,
    required this.onRetry,
    required this.userName,
    required this.userEmoji,
    required this.avatarUrl,
    required this.partnerName,
    required this.partnerAvatarUrl,
    required this.isPaired,
    required this.coupleId,
    required this.partnerOnline,
    required this.unreadNotificationCount,
    required this.togetherDays,
    this.anniversaryDate,
  });

  final bool isDarkMode;
  final ValueChanged<bool> onDarkModeChanged;
  final VoidCallback onNotificationTap;
  final VoidCallback onPairingTap;
  final VoidCallback onProfileTap;
  final VoidCallback onChatTap;
  final VoidCallback onMemoriesTap;
  final VoidCallback onDiaryTap;
  final VoidCallback onNotesTap;
  final VoidCallback onLocationTap;
  final VoidCallback onSettingsTap;
  final bool isLoading;
  final String? error;
  final VoidCallback onRetry;
  final String userName;
  final String userEmoji;
  final String? avatarUrl;
  final String? partnerName;
  final String? partnerAvatarUrl;
  final bool isPaired;
  final String? coupleId;
  final bool partnerOnline;
  final int unreadNotificationCount;
  final int togetherDays;
  final DateTime? anniversaryDate;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = TogetherMotion.shouldReduceMotion(context);

    return Scaffold(
      // GradientBackground already follows the light/dark theme.
      body: GradientBackground(
        child: SafeArea(
          child: AnimatedSwitcher(
            duration: TogetherMotion.getDuration(context, TogetherMotion.mediumSlow),
            switchInCurve: TogetherMotion.emphasized,
            switchOutCurve: TogetherMotion.standard,
            child: _buildBody(context, reduceMotion),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, bool reduceMotion) {
    if (isLoading) {
      return const HomeLoadingSkeleton(key: ValueKey('home_loading'));
    }
    if (error != null && error!.isNotEmpty) {
      return _ErrorState(
        key: const ValueKey('home_error'),
        message: error!,
        onRetry: onRetry,
      );
    }
    if (!isPaired) {
      return _UnpairedState(
        key: const ValueKey('home_unpaired'),
        onPairingTap: onPairingTap,
        onNotificationTap: onNotificationTap,
        isDarkMode: isDarkMode,
        onDarkModeChanged: onDarkModeChanged,
        avatarUrl: avatarUrl,
        userName: userName,
      );
    }
    return _PairedHomeContent(
      key: const ValueKey('home_paired'),
      isDarkMode: isDarkMode,
      onDarkModeChanged: onDarkModeChanged,
      onNotificationTap: onNotificationTap,
      onProfileTap: onProfileTap,
      onChatTap: onChatTap,
      onMemoriesTap: onMemoriesTap,
      onDiaryTap: onDiaryTap,
      onNotesTap: onNotesTap,
      onLocationTap: onLocationTap,
      onSettingsTap: onSettingsTap,
      userName: userName,
      userEmoji: userEmoji,
      avatarUrl: avatarUrl,
      partnerName: partnerName,
      partnerAvatarUrl: partnerAvatarUrl,
      partnerOnline: partnerOnline,
      unreadNotificationCount: unreadNotificationCount,
      togetherDays: togetherDays,
      anniversaryDate: anniversaryDate,
      reduceMotion: reduceMotion,
    );
  }
}

class _PairedHomeContent extends StatelessWidget {
  const _PairedHomeContent({
    super.key,
    required this.isDarkMode,
    required this.onDarkModeChanged,
    required this.onNotificationTap,
    required this.onProfileTap,
    required this.onChatTap,
    required this.onMemoriesTap,
    required this.onDiaryTap,
    required this.onNotesTap,
    required this.onLocationTap,
    required this.onSettingsTap,
    required this.userName,
    required this.userEmoji,
    required this.avatarUrl,
    required this.partnerName,
    required this.partnerAvatarUrl,
    required this.partnerOnline,
    required this.unreadNotificationCount,
    required this.togetherDays,
    required this.anniversaryDate,
    required this.reduceMotion,
  });

  final bool isDarkMode;
  final ValueChanged<bool> onDarkModeChanged;
  final VoidCallback onNotificationTap;
  final VoidCallback onProfileTap;
  final VoidCallback onChatTap;
  final VoidCallback onMemoriesTap;
  final VoidCallback onDiaryTap;
  final VoidCallback onNotesTap;
  final VoidCallback onLocationTap;
  final VoidCallback onSettingsTap;
  final String userName;
  final String userEmoji;
  final String? avatarUrl;
  final String? partnerName;
  final String? partnerAvatarUrl;
  final bool partnerOnline;
  final int unreadNotificationCount;
  final int togetherDays;
  final DateTime? anniversaryDate;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width >= 900
        ? 32.0
        : width >= 600
            ? 24.0
            : 16.0;
    final crossAxisCount = width >= 900 ? 3 : 2;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 12, horizontal, 8),
            child: _HomeTopBar(
              isDarkMode: isDarkMode,
              onDarkModeChanged: onDarkModeChanged,
              onNotificationTap: onNotificationTap,
              onProfileTap: onProfileTap,
              avatarUrl: avatarUrl,
              unreadNotificationCount: unreadNotificationCount,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(horizontal, 8, horizontal, 16),
            child: _CoupleSection(
              userEmoji: userEmoji,
              userName: userName,
              avatarUrl: avatarUrl,
              partnerName: partnerName,
              partnerAvatarUrl: partnerAvatarUrl,
              partnerOnline: partnerOnline,
              togetherDays: togetherDays,
              anniversaryDate: anniversaryDate,
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 24),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: width >= 900 ? 1.45 : 1.25,
            ),
            delegate: SliverChildListDelegate.fixed([
              _QuickActionCard(
                icon: Icons.chat_bubble_rounded,
                title: 'Chat',
                subtitle: 'Send a message',
                accent: TogetherColors.primary,
                onTap: onChatTap,
              ),
              _QuickActionCard(
                icon: Icons.photo_library_rounded,
                title: 'Memories',
                subtitle: 'Shared moments',
                accent: TogetherColors.accent,
                onTap: onMemoriesTap,
              ),
              _QuickActionCard(
                icon: Icons.menu_book_rounded,
                title: 'Diary',
                subtitle: 'Daily reflections',
                accent: TogetherColors.secondary,
                onTap: onDiaryTap,
              ),
              _QuickActionCard(
                icon: Icons.sticky_note_2_rounded,
                title: 'Notes',
                subtitle: 'Little reminders',
                accent: TogetherColors.success,
                onTap: onNotesTap,
              ),
              _QuickActionCard(
                icon: Icons.location_on_rounded,
                title: 'Location',
                subtitle: 'Share with consent',
                accent: TogetherColors.warning,
                onTap: onLocationTap,
              ),
              _QuickActionCard(
                icon: Icons.settings_rounded,
                title: 'Settings',
                subtitle: 'Preferences',
                accent: TogetherColors.primary,
                onTap: onSettingsTap,
              ),
            ]),
          ),
        ),
      ],
    );
  }
}

class _HomeTopBar extends StatelessWidget {
  const _HomeTopBar({
    required this.isDarkMode,
    required this.onDarkModeChanged,
    required this.onNotificationTap,
    required this.onProfileTap,
    required this.avatarUrl,
    required this.unreadNotificationCount,
  });

  final bool isDarkMode;
  final ValueChanged<bool> onDarkModeChanged;
  final VoidCallback onNotificationTap;
  final VoidCallback onProfileTap;
  final String? avatarUrl;
  final int unreadNotificationCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary =
        isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return Row(
      children: [
        GestureDetector(
          onTap: onProfileTap,
          child: CircleAvatar(
            radius: 22,
            backgroundColor: TogetherColors.primary.withValues(alpha: 0.15),
            backgroundImage:
                avatarUrl != null && avatarUrl!.isNotEmpty ? NetworkImage(avatarUrl!) : null,
            child: (avatarUrl == null || avatarUrl!.isEmpty)
                ? const Icon(Icons.person_rounded, color: TogetherColors.primary)
                : null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Together V3',
                style: TogetherTypography.titleLarge.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Your shared space',
                style: TogetherTypography.bodySmall.copyWith(color: secondary),
              ),
            ],
          ),
        ),
        _IconGlassButton(
          tooltip: 'Toggle dark mode',
          onTap: () => onDarkModeChanged(!isDarkMode),
          child: Icon(
            isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
            color: textColor,
            size: 20,
          ),
        ),
        const SizedBox(width: 8),
        Stack(
          clipBehavior: Clip.none,
          children: [
            _IconGlassButton(
              tooltip: 'Notifications',
              onTap: onNotificationTap,
              child: Icon(Icons.notifications_rounded, color: textColor, size: 20),
            ),
            if (unreadNotificationCount > 0)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: TogetherColors.accent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: isDark ? TogetherColors.darkBackground : Colors.white),
                  ),
                  constraints: const BoxConstraints(minWidth: 18),
                  child: Text(
                    unreadNotificationCount > 99 ? '99+' : '$unreadNotificationCount',
                    style: TogetherTypography.labelSmall.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _IconGlassButton extends StatelessWidget {
  const _IconGlassButton({
    required this.child,
    required this.onTap,
    required this.tooltip,
  });

  final Widget child;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GlassCard(
        onTap: onTap,
        radius: TogetherGlass.radiusSmall,
        padding: const EdgeInsets.all(10),
        blur: TogetherGlass.blurSubtle,
        child: child,
      ),
    );
  }
}

class _CoupleSection extends StatelessWidget {
  const _CoupleSection({
    required this.userEmoji,
    required this.userName,
    required this.avatarUrl,
    required this.partnerName,
    required this.partnerAvatarUrl,
    required this.partnerOnline,
    required this.togetherDays,
    required this.anniversaryDate,
  });

  final String userEmoji;
  final String userName;
  final String? avatarUrl;
  final String? partnerName;
  final String? partnerAvatarUrl;
  final bool partnerOnline;
  final int togetherDays;
  final DateTime? anniversaryDate;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary =
        isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      radius: TogetherGlass.radiusLarge,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CoupleAvatarWidget(
                userAvatarUrl: avatarUrl,
                partnerAvatarUrl: partnerAvatarUrl,
                partnerName: partnerName,
                partnerOnline: partnerOnline,
                size: 72,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '$userEmoji $userName & ${partnerName ?? 'Partner'}',
            style: TogetherTypography.titleMedium.copyWith(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AnimatedCounter(
                value: togetherDays,
                style: TogetherTypography.headlineMedium.copyWith(
                  color: TogetherColors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'days together',
                  style: TogetherTypography.bodyMedium.copyWith(color: secondary),
                ),
              ),
            ],
          ),
          if (anniversaryDate != null) ...[
            const SizedBox(height: 8),
            Text(
              'Anniversary: ${_formatDate(anniversaryDate!)}',
              style: TogetherTypography.labelMedium.copyWith(color: secondary),
            ),
          ],
        ],
      ),
    );
  }

  static String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary =
        isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      radius: TogetherGlass.radiusMedium,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            child: Icon(icon, color: accent, size: 22),
          ),
          const Spacer(),
          Text(
            title,
            style: TogetherTypography.titleMedium.copyWith(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TogetherTypography.bodySmall.copyWith(color: secondary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _UnpairedState extends StatelessWidget {
  const _UnpairedState({
    super.key,
    required this.onPairingTap,
    required this.onNotificationTap,
    required this.isDarkMode,
    required this.onDarkModeChanged,
    required this.avatarUrl,
    required this.userName,
  });

  final VoidCallback onPairingTap;
  final VoidCallback onNotificationTap;
  final bool isDarkMode;
  final ValueChanged<bool> onDarkModeChanged;
  final String? avatarUrl;
  final String userName;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: _HomeTopBar(
            isDarkMode: isDarkMode,
            onDarkModeChanged: onDarkModeChanged,
            onNotificationTap: onNotificationTap,
            onProfileTap: () {},
            avatarUrl: avatarUrl,
            unreadNotificationCount: 0,
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: UnpairedEmptyState(onPair: onPairingTap),
          ),
        ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ErrorStateWidget(
          message: message,
          onRetry: onRetry,
        ),
      ),
    );
  }
}

class ErrorStateWidget extends StatelessWidget {
  const ErrorStateWidget({
    super.key,
    required this.message,
    required this.onRetry,
    this.title = 'Something went wrong',
    this.retryLabel = 'Retry',
  });

  final String title;
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary =
        isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return TogetherGlass.adaptive(
      context: context,
      blur: TogetherGlass.blurLight,
      opacity: TogetherGlass.opacityMedium,
      radius: TogetherGlass.radiusXLarge,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: TogetherColors.error.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(TogetherGlass.radiusLarge),
              border: Border.all(color: TogetherColors.error.withValues(alpha: 0.3)),
            ),
            child: const Icon(Icons.error_outline_rounded, color: TogetherColors.error, size: 36),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: TogetherTypography.headlineSmall.copyWith(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: TogetherTypography.bodyMedium.copyWith(color: secondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 44,
            child: Material(
              color: TogetherColors.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(TogetherGlass.radiusMedium),
              child: InkWell(
                onTap: onRetry,
                borderRadius: BorderRadius.circular(TogetherGlass.radiusMedium),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.refresh_rounded, color: TogetherColors.primary, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        retryLabel,
                        style: TogetherTypography.labelLarge.copyWith(
                          color: TogetherColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
