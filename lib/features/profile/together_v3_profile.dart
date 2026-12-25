import 'package:flutter/material.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_glass.dart';
import '../../core/theme/together_typography.dart';
import '../../core/widgets/gradient_background.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_loading.dart';
import '../../core/widgets/empty_state_widget.dart';

class ProfileV3Screen extends StatelessWidget {
  const ProfileV3Screen({
    super.key,
    required this.onBack,
    required this.onEditProfile,
    required this.onSignOut,
    required this.onDisconnect,
    required this.onPair,
    required this.onDarkModeChanged,
    required this.profile,
    required this.partnerProfile,
    required this.isPaired,
    required this.coupleId,
    required this.coupleCreatedAt,
    required this.avatarUrl,
    required this.partnerAvatarUrl,
    required this.isLoading,
    required this.error,
    required this.onRefresh,
    required this.isDarkMode,
  });

  final VoidCallback onBack;
  final VoidCallback onEditProfile;
  final VoidCallback onSignOut;
  final VoidCallback onDisconnect;
  final VoidCallback onPair;
  final ValueChanged<bool> onDarkModeChanged;
  final Map<String, dynamic>? profile;
  final Map<String, dynamic>? partnerProfile;
  final bool isPaired;
  final String? coupleId;
  final DateTime? coupleCreatedAt;
  final String? avatarUrl;
  final String? partnerAvatarUrl;
  final bool isLoading;
  final String? error;
  final VoidCallback onRefresh;
  final bool isDarkMode;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const GradientBackground(child: ProfileLoadingSkeleton());
    }

    if (error != null) {
      return GradientBackground(
        child: ProfileErrorState(
          message: error!,
          onRetry: onRefresh,
        ),
      );
    }

    return GradientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: CustomScrollView(
          slivers: [
            _buildAppBar(context),
            SliverToBoxAdapter(
              child: _buildConstrainedContent(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SliverAppBar(
      pinned: true,
      elevation: 0,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      leading: GlassIconButton(
        onPressed: onBack,
        icon: const Icon(Icons.arrow_back_ios_new, size: 20),
        variant: GlassIconButtonVariant.standard,
        size: GlassIconButtonSize.medium,
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: GlassIconButton(
            onPressed: () => onDarkModeChanged(!isDarkMode),
            icon: Icon(
              isDarkMode ? Icons.light_mode : Icons.dark_mode,
              size: 22,
            ),
            variant: GlassIconButtonVariant.standard,
            size: GlassIconButtonSize.medium,
            tooltip: isDarkMode ? 'Switch to light mode' : 'Switch to dark mode',
          ),
        ),
      ],
      expandedHeight: 0,
      flexibleSpace: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [TogetherColors.darkBackground, Colors.transparent]
                : [TogetherColors.lightBackground, Colors.transparent],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
      ),
    );
  }

  Widget _buildConstrainedContent(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ProfileHeader(
                profile: profile,
                avatarUrl: avatarUrl,
                onEditProfile: onEditProfile,
              ),
              const SizedBox(height: 20),
              if (isPaired) ...[
                _TogetherSection(
                  partnerProfile: partnerProfile,
                  partnerAvatarUrl: partnerAvatarUrl,
                  coupleId: coupleId,
                  coupleCreatedAt: coupleCreatedAt,
                  onDisconnect: onDisconnect,
                ),
                const SizedBox(height: 20),
              ] else ...[
                ProfileUnpairedState(onPair: onPair),
                const SizedBox(height: 20),
              ],
              _PersonalInfoSection(profile: profile),
              const SizedBox(height: 20),
              _AccountSection(),
              const SizedBox(height: 20),
              _AccountActions(
                onSignOut: onSignOut,
                onDisconnect: isPaired ? onDisconnect : null,
                isPaired: isPaired,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvatarWithRing extends StatelessWidget {
  const _AvatarWithRing({
    required this.imageUrl,
    required this.radius,
    this.borderWidth = 3,
    this.placeholder,
  });

  final String? imageUrl;
  final double radius;
  final double borderWidth;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _GradientRingPainter(
        gradientColors: const [TogetherColors.primary, TogetherColors.accent],
        borderWidth: borderWidth,
        radius: radius,
      ),
      child: Padding(
        padding: EdgeInsets.all(borderWidth),
        child: CircleAvatar(
          radius: radius - borderWidth,
          backgroundColor: TogetherColors.primary.withValues(alpha: 0.15),
          backgroundImage: imageUrl != null ? NetworkImage(imageUrl!) : null,
          child: imageUrl == null
              ? (placeholder ??
                  Icon(
                    Icons.person,
                    size: (radius - borderWidth) * 0.6,
                    color: TogetherColors.primary,
                  ))
              : null,
        ),
      ),
    );
  }
}

class _GradientRingPainter extends CustomPainter {
  const _GradientRingPainter({
    required this.gradientColors,
    required this.borderWidth,
    required this.radius,
  });

  final List<Color> gradientColors;
  final double borderWidth;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..shader = SweepGradient(
        colors: gradientColors,
        stops: const [0.0, 0.5, 1.0],
        transform: const GradientRotation(-0.5 * 3.14159),
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius - borderWidth / 2, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return oldDelegate is _GradientRingPainter &&
        oldDelegate.gradientColors != gradientColors &&
        oldDelegate.borderWidth != borderWidth &&
        oldDelegate.radius != radius;
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.profile,
    required this.avatarUrl,
    required this.onEditProfile,
  });

  final Map<String, dynamic>? profile;
  final String? avatarUrl;
  final VoidCallback onEditProfile;

  @override
  Widget build(BuildContext context) {
    final name = profile?['name'] as String? ?? 'Unknown';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;
    final username = profile?['username'] as String? ?? '';
    final bio = profile?['bio'] as String? ?? '';

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _AvatarWithRing(
            imageUrl: avatarUrl,
            radius: 56,
            placeholder: Text(
              name.isNotEmpty ? name[0].toUpperCase() : '?',
              style: TogetherTypography.headlineMedium.copyWith(
                color: TogetherColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            name,
            style: TogetherTypography.headlineSmall.copyWith(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
            textAlign: TextAlign.center,
          ),
          if (username.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '@$username',
              style: TogetherTypography.bodyMedium.copyWith(
                color: textColorSecondary,
              ),
            ),
          ],
          if (bio.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              bio,
              style: TogetherTypography.bodyMedium.copyWith(
                color: textColorSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 16),
          GlassButton(
            onPressed: onEditProfile,
            variant: GlassButtonVariant.secondary,
            size: GlassButtonSize.medium,
            icon: const Icon(Icons.edit_outlined, size: 18),
            child: const Text('Edit Profile'),
          ),
        ],
      ),
    );
  }
}

class _TogetherSection extends StatelessWidget {
  const _TogetherSection({
    required this.partnerProfile,
    required this.partnerAvatarUrl,
    required this.coupleId,
    required this.coupleCreatedAt,
    required this.onDisconnect,
  });

  final Map<String, dynamic>? partnerProfile;
  final String? partnerAvatarUrl;
  final String? coupleId;
  final DateTime? coupleCreatedAt;
  final VoidCallback onDisconnect;

  int? _calculateDaysTogether() {
    if (coupleCreatedAt == null) return null;
    final now = DateTime.now();
    final difference = now.difference(coupleCreatedAt!);
    return difference.inDays;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    final partnerName = partnerProfile?['name'] as String? ?? 'Partner';
    final partnerUsername = partnerProfile?['username'] as String? ?? '';
    final daysTogether = _calculateDaysTogether();

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: TogetherColors.primaryGradient,
                  borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
                ),
                child: const Icon(Icons.favorite, size: 20, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Together',
                      style: TogetherTypography.titleMedium.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Connected as a couple',
                      style: TogetherTypography.bodySmall.copyWith(
                        color: textColorSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (coupleId != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: TogetherColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
                    border: Border.all(
                      color: TogetherColors.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    'Pair ID: ${coupleId!.substring(0, 8).toUpperCase()}',
                    style: TogetherTypography.labelSmall.copyWith(
                      color: TogetherColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _AvatarWithRing(
                imageUrl: partnerAvatarUrl,
                radius: 40,
                borderWidth: 2.5,
                placeholder: Text(
                  partnerName.isNotEmpty ? partnerName[0].toUpperCase() : '?',
                  style: TogetherTypography.titleLarge.copyWith(
                    color: TogetherColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      partnerName,
                      style: TogetherTypography.headlineSmall.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (partnerUsername.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '@$partnerUsername',
                        style: TogetherTypography.bodyMedium.copyWith(
                          color: textColorSecondary,
                        ),
                      ),
                    ],
                    if (daysTogether != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          gradient: TogetherColors.accentGradient,
                          borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.calendar_today,
                              size: 12,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$daysTogether day${daysTogether == 1 ? '' : 's'} together',
                              style: TogetherTypography.labelMedium.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PersonalInfoSection extends StatelessWidget {
  const _PersonalInfoSection({required this.profile});

  final Map<String, dynamic>? profile;

  @override
  Widget build(BuildContext context) {
    final name = profile?['name'] as String? ?? '';
    final bio = profile?['bio'] as String? ?? '';
    final phone = profile?['phone'] as String? ?? '';
    final email = profile?['email'] as String? ?? '';

    return GlassCardWithHeader(
      title: 'Personal Info',
      subtitle: 'Your profile details',
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _InfoRow(
            icon: Icons.person_outline,
            label: 'Name',
            value: name.isNotEmpty ? name : 'Not set',
            iconColor: TogetherColors.primary,
          ),
          if (bio.isNotEmpty) ...[
            const SizedBox(height: 12),
            _InfoRow(
              icon: Icons.info_outline,
              label: 'Bio',
              value: bio,
              iconColor: TogetherColors.accent,
            ),
          ],
          if (phone.isNotEmpty) ...[
            const SizedBox(height: 12),
            _InfoRow(
              icon: Icons.phone_outlined,
              label: 'Phone',
              value: phone,
              iconColor: TogetherColors.success,
            ),
          ],
          if (email.isNotEmpty) ...[
            const SizedBox(height: 12),
            _InfoRow(
              icon: Icons.email_outlined,
              label: 'Email',
              value: email,
              iconColor: TogetherColors.warning,
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.iconColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
          ),
          child: Icon(icon, size: 20, color: iconColor),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TogetherTypography.labelSmall.copyWith(
                  color: textColorSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TogetherTypography.bodyMedium.copyWith(
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
class _AccountSection extends StatelessWidget {
  const _AccountSection();

  @override
  Widget build(BuildContext context) {
    final items = [
      _AccountItem(
        icon: Icons.lock_outline,
        title: 'Privacy',
        subtitle: 'Manage your privacy settings',
        onTap: () {},
      ),
      _AccountItem(
        icon: Icons.notifications_outlined,
        title: 'Notifications',
        subtitle: 'Configure notification preferences',
        onTap: () {},
      ),
      _AccountItem(
        icon: Icons.palette_outlined,
        title: 'Appearance',
        subtitle: 'Theme, font size, and display',
        onTap: () {},
      ),
      _AccountItem(
        icon: Icons.security_outlined,
        title: 'Security',
        subtitle: 'Password, 2FA, and sessions',
        onTap: () {},
      ),
      _AccountItem(
        icon: Icons.help_outline,
        title: 'Help & Support',
        subtitle: 'FAQ, contact us, and feedback',
        onTap: () {},
      ),
    ];

    return GlassCard(
      padding: const EdgeInsets.all(4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(
              'Account',
              style: TogetherTypography.titleMedium.copyWith(
                color: Theme.of(context).brightness == Brightness.dark
                    ? TogetherColors.darkText
                    : TogetherColors.lightText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ...items.asMap().entries.map((entry) {
            final index = entry.key;
            final item = entry.value;
            return Column(
              children: [
                item,
                if (index < items.length - 1)
                  Divider(
                    height: 1,
                    thickness: 0.5,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? TogetherColors.darkBorder
                        : TogetherColors.lightBorder,
                    indent: 56,
                    endIndent: 16,
                  ),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _AccountItem extends StatelessWidget {
  const _AccountItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return GlassCard(
      onTap: onTap,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      radius: TogetherGlass.radiusSmall,
      blur: TogetherGlass.blurSubtle,
      opacity: TogetherGlass.opacityLight,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: TogetherColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
            ),
            child: Icon(icon, size: 22, color: TogetherColors.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TogetherTypography.bodyLarge.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TogetherTypography.bodySmall.copyWith(
                    color: textColorSecondary,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right,
            size: 22,
            color: textColorSecondary.withValues(alpha: 0.5),
          ),
        ],
      ),
    );
  }
}

class _AccountActions extends StatelessWidget {
  const _AccountActions({
    required this.onSignOut,
    required this.onDisconnect,
    required this.isPaired,
  });

  final VoidCallback onSignOut;
  final VoidCallback? onDisconnect;
  final bool isPaired;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Account Actions',
            style: TogetherTypography.titleMedium.copyWith(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          if (isPaired && onDisconnect != null) ...[
            GlassButton(
              onPressed: () => _showDisconnectDialog(context),
              variant: GlassButtonVariant.tertiary,
              size: GlassButtonSize.large,
              expanded: true,
              icon: const Icon(Icons.link_off, size: 20),
              child: const Text('Disconnect from Partner'),
            ),
            const SizedBox(height: 12),
          ],
          GlassButton(
            onPressed: () => _showSignOutDialog(context),
            variant: GlassButtonVariant.destructive,
            size: GlassButtonSize.large,
            expanded: true,
            icon: const Icon(Icons.logout, size: 20),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDisconnectDialog(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _ConfirmationDialog(
        title: 'Disconnect from Partner',
        message:
            'This will unlink you from your partner. You\'ll no longer share locations, moments, or notifications. You can pair again later.',
        confirmText: 'Disconnect',
        cancelText: 'Cancel',
        isDestructive: true,
      ),
    );
    if (confirmed == true) {
      onDisconnect!();
    }
  }

  Future<void> _showSignOutDialog(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _ConfirmationDialog(
        title: 'Sign Out',
        message: 'Are you sure you want to sign out? You\'ll need to sign in again to access your account.',
        confirmText: 'Sign Out',
        cancelText: 'Cancel',
        isDestructive: true,
      ),
    );
    if (confirmed == true) {
      onSignOut();
    }
  }
}

class _ConfirmationDialog extends StatelessWidget {
  const _ConfirmationDialog({
    required this.title,
    required this.message,
    required this.confirmText,
    required this.cancelText,
    this.isDestructive = false,
  });

  final String title;
  final String message;
  final String confirmText;
  final String cancelText;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return AlertDialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      contentPadding: EdgeInsets.zero,
      content: TogetherGlass.adaptive(
        context: context,
        blur: TogetherGlass.blurStrong,
        opacity: TogetherGlass.opacityStrong,
        radius: TogetherGlass.radiusLarge,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TogetherTypography.titleLarge.copyWith(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: TogetherTypography.bodyMedium.copyWith(
                color: textColorSecondary,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: GlassButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    variant: GlassButtonVariant.ghost,
                    size: GlassButtonSize.medium,
                    expanded: true,
                    child: Text(cancelText),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GlassButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    variant: isDestructive ? GlassButtonVariant.destructive : GlassButtonVariant.primary,
                    size: GlassButtonSize.medium,
                    expanded: true,
                    child: Text(confirmText),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileLoadingSkeleton extends StatelessWidget {
  const ProfileLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            elevation: 0,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            leading: GlassSkeletonLoader(width: 44, height: 44, borderRadius: TogetherGlass.radiusMedium),
            expandedHeight: 0,
          ),
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  child: Column(
                    children: [
                      GlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            GlassSkeletonLoader(
                              width: 112,
                              height: 112,
                              borderRadius: 56,
                            ),
                            const SizedBox(height: 16),
                            GlassSkeletonLoader(width: 180, height: 28, borderRadius: TogetherGlass.radiusSmall),
                            const SizedBox(height: 8),
                            GlassSkeletonLoader(width: 120, height: 18, borderRadius: TogetherGlass.radiusSmall),
                            const SizedBox(height: 12),
                            GlassSkeletonLoader(width: 200, height: 20, borderRadius: TogetherGlass.radiusSmall),
                            const SizedBox(height: 16),
                            GlassSkeletonLoader(width: 140, height: 48, borderRadius: TogetherGlass.radiusMedium),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      GlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                GlassSkeletonLoader(width: 40, height: 40, borderRadius: TogetherGlass.radiusSmall),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      GlassSkeletonLoader(width: 100, height: 20, borderRadius: TogetherGlass.radiusSmall),
                                      const SizedBox(height: 4),
                                      GlassSkeletonLoader(width: 140, height: 16, borderRadius: TogetherGlass.radiusSmall),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                GlassSkeletonLoader(width: 80, height: 80, borderRadius: 40),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      GlassSkeletonLoader(width: 140, height: 24, borderRadius: TogetherGlass.radiusSmall),
                                      const SizedBox(height: 4),
                                      GlassSkeletonLoader(width: 100, height: 16, borderRadius: TogetherGlass.radiusSmall),
                                      const SizedBox(height: 8),
                                      GlassSkeletonLoader(width: 160, height: 28, borderRadius: TogetherGlass.radiusSmall),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      GlassCardWithHeader(
                        title: 'Personal Info',
                        subtitle: 'Your profile details',
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: List.generate(4, (index) => Padding(
                            padding: EdgeInsets.only(bottom: index == 3 ? 0 : 12),
                            child: Row(
                              children: [
                                GlassSkeletonLoader(width: 36, height: 36, borderRadius: TogetherGlass.radiusSmall),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      GlassSkeletonLoader(width: 60, height: 14, borderRadius: TogetherGlass.radiusSmall),
                                      const SizedBox(height: 2),
                                      GlassSkeletonLoader(width: 120, height: 18, borderRadius: TogetherGlass.radiusSmall),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          )),
                        ),
                      ),
                      const SizedBox(height: 20),
                      GlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GlassSkeletonLoader(width: 120, height: 20, borderRadius: TogetherGlass.radiusSmall),
                            const SizedBox(height: 16),
                            ...List.generate(2, (index) => Column(
                              children: [
                                GlassSkeletonLoader(width: double.infinity, height: 56, borderRadius: TogetherGlass.radiusSmall),
                                if (index == 0) const SizedBox(height: 12),
                              ],
                            )),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      GlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GlassSkeletonLoader(width: 140, height: 20, borderRadius: TogetherGlass.radiusSmall),
                            const SizedBox(height: 16),
                            GlassSkeletonLoader(width: double.infinity, height: 48, borderRadius: TogetherGlass.radiusMedium),
                            const SizedBox(height: 12),
                            GlassSkeletonLoader(width: double.infinity, height: 48, borderRadius: TogetherGlass.radiusMedium),
                          ],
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

class ProfileUnpairedState extends StatelessWidget {
  const ProfileUnpairedState({super.key, this.onPair});

  final VoidCallback? onPair;

  @override
  Widget build(BuildContext context) {
    return EmptyStateWidget(
      title: 'Not Paired',
      subtitle: 'Connect with your partner to share locations, moments, and stay in sync.',
      icon: const _PairingIcon(),
      actionLabel: 'Pair with Partner',
      onAction: onPair ?? () {},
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

class ProfileErrorState extends StatelessWidget {
  const ProfileErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final textColorSecondary = isDark ? TogetherColors.darkTextSecondary : TogetherColors.lightTextSecondary;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: TogetherGlass.adaptive(
            context: context,
            blur: TogetherGlass.blurLight,
            opacity: TogetherGlass.opacityMedium,
            radius: TogetherGlass.radiusXLarge,
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: TogetherColors.error.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(TogetherGlass.radiusLarge),
                    border: Border.all(
                      color: TogetherColors.error.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Icon(
                    Icons.error_outline,
                    size: 40,
                    color: TogetherColors.error,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Something went wrong',
                  style: TogetherTypography.headlineSmall.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  style: TogetherTypography.bodyMedium.copyWith(
                    color: textColorSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                GlassButton(
                  onPressed: onRetry,
                  variant: GlassButtonVariant.primary,
                  size: GlassButtonSize.large,
                  expanded: true,
                  icon: const Icon(Icons.refresh, size: 20),
                  child: const Text('Try Again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
