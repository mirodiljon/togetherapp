import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/theme_controller.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_glass.dart';
import '../../core/theme/together_motion.dart';
import '../../core/theme/together_typography.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/glass_loading.dart';
import '../../core/widgets/gradient_background.dart';

class SettingsV3Screen extends StatefulWidget {
  const SettingsV3Screen({
    super.key,
    required this.themeController,
    required this.onThemeChanged,
    required this.isDarkMode,
    required this.onSignOut,
    required this.onDisconnect,
    required this.onPairing,
    required this.isPaired,
    required this.isLoading,
    required this.onRefresh,
    required this.onLocationSharingTap,
    required this.locationSharingActive,
    this.onNotificationPreferenceChanged,
  });

  final ThemeController themeController;
  final ValueChanged<ThemeModeOption> onThemeChanged;
  final bool isDarkMode;
  final VoidCallback onSignOut;
  final VoidCallback onDisconnect;
  final VoidCallback onPairing;
  final bool isPaired;
  final bool isLoading;
  final VoidCallback onRefresh;
  final VoidCallback onLocationSharingTap;
  final bool locationSharingActive;
  final void Function(String preferenceKey, bool value)?
      onNotificationPreferenceChanged;

  @override
  State<SettingsV3Screen> createState() => _SettingsV3ScreenState();
}

class _SettingsV3ScreenState extends State<SettingsV3Screen> {
  static const String _fallbackVersion = '1.0.0+1';

  static const String _accountErrorMessage =
      'Unable to load account details. Check your connection and try again.';

  final String _appVersion = _fallbackVersion;

  User? _currentUser;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadAccountInfo();
  }

  void _loadAccountInfo() {
    User? user;
    Object? failure;
    try {
      user = Supabase.instance.client.auth.currentUser;
    } catch (error) {
      failure = error;
    }
    if (!mounted) return;
    setState(() {
      _currentUser = user;
      _errorMessage = failure == null ? null : _accountErrorMessage;
    });
  }

  Future<void> _handleRefresh() async {
    _loadAccountInfo();
    widget.onRefresh();
  }

  Future<void> _handleRetry() async {
    _loadAccountInfo();
    widget.onRefresh();
  }

  void _selectTheme(ThemeModeOption mode) {
    if (widget.themeController.mode == mode) return;
    widget.themeController.setThemeMode(mode);
    widget.onThemeChanged(mode);
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await _ConfirmationDialog.show(
      context,
      title: 'Sign out of Together?',
      message:
          'You will be signed out on this device. You can sign back in at any '
          'time to reconnect with your partner.',
      confirmLabel: 'Sign out',
    );
    if (!confirmed || !mounted) return;
    widget.onSignOut();
  }

  Future<void> _confirmDisconnect() async {
    final confirmed = await _ConfirmationDialog.show(
      context,
      title: 'Disconnect from your partner?',
      message:
          'This will unlink your accounts. You will both stop sharing '
          'locations, memories, and messages until you pair again.',
      confirmLabel: 'Disconnect',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    widget.onDisconnect();
  }

  Future<void> _showInfoDialog({
    required String title,
    required String message,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => _InfoDialog(
        title: title,
        message: message,
      ),
    );
  }

  void Function(bool)? _notificationChanged(String preferenceKey) {
    final callback = widget.onNotificationPreferenceChanged;
    if (callback == null) return null;
    return (value) => callback(preferenceKey, value);
  }

  Widget _buildDivider(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Divider(
      height: 1,
      thickness: 1,
      indent: 70,
      color: isDark ? TogetherColors.darkBorder : TogetherColors.lightBorder,
    );
  }

  Widget _buildChevron(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Icon(
      Icons.chevron_right,
      size: 20,
      color: isDark
          ? TogetherColors.darkTextSecondary
          : TogetherColors.lightTextSecondary,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) {
      return const GradientBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(
            child: GlassLoadingOverlay(
              message: 'Loading settings',
              subMessage: 'Fetching your preferences',
            ),
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return _buildErrorState(context);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;

    return GradientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: RefreshIndicator(
                color: TogetherColors.primary,
                backgroundColor: isDark
                    ? TogetherColors.darkSurface
                    : TogetherColors.lightSurface,
                onRefresh: _handleRefresh,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverAppBar(
                      pinned: true,
                      elevation: 0,
                      backgroundColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      title: Text(
                        'Settings',
                        style: TogetherTypography.headlineSmall.copyWith(
                          color: titleColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      actions: [
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: GlassIconButton(
                            onPressed: _handleRefresh,
                            icon: const Icon(Icons.refresh, size: 22),
                            variant: GlassIconButtonVariant.standard,
                            size: GlassIconButtonSize.medium,
                            tooltip: 'Refresh',
                          ),
                        ),
                      ],
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ..._buildAppearanceSection(),
                            const SizedBox(height: 24),
                            ..._buildNotificationsSection(context),
                            const SizedBox(height: 24),
                            ..._buildPrivacySection(),
                            const SizedBox(height: 24),
                            ..._buildSecuritySection(context),
                            const SizedBox(height: 24),
                            ..._buildAboutSection(context),
                            const SizedBox(height: 28),
                            _buildFooter(context),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;

    return GradientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: GlassCard(
                margin: const EdgeInsets.all(24),
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: TogetherColors.error.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.error_outline,
                        color: TogetherColors.error,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Something went wrong',
                      style: TogetherTypography.titleLarge.copyWith(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage ?? 'An unexpected error occurred.',
                      textAlign: TextAlign.center,
                      style: TogetherTypography.bodyMedium.copyWith(
                        color: secondary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    GlassButton(
                      onPressed: _handleRetry,
                      icon: const Icon(Icons.refresh, size: 18),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildAppearanceSection() {
    final mode = widget.themeController.mode;
    return [
      const _SettingsSection(
        title: 'Appearance',
        icon: Icons.palette_outlined,
      ),
      GlassCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            _ThemeOptionItem(
              icon: Icons.brightness_auto_outlined,
              title: 'System default',
              subtitle: 'Follow your device appearance',
              isSelected: mode == ThemeModeOption.system,
              onTap: () => _selectTheme(ThemeModeOption.system),
            ),
            _buildDivider(context),
            _ThemeOptionItem(
              icon: Icons.light_mode_outlined,
              title: 'Light',
              subtitle: 'Always use the light appearance',
              isSelected: mode == ThemeModeOption.light,
              onTap: () => _selectTheme(ThemeModeOption.light),
            ),
            _buildDivider(context),
            _ThemeOptionItem(
              icon: Icons.dark_mode_outlined,
              title: 'Dark',
              subtitle: 'Always use the dark appearance',
              isSelected: mode == ThemeModeOption.dark,
              onTap: () => _selectTheme(ThemeModeOption.dark),
            ),
            _buildDivider(context),
            _ThemePreviewIndicator(
              mode: mode,
              isDarkMode: widget.isDarkMode,
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildNotificationsSection(BuildContext context) {
    return [
      const _SettingsSection(
        title: 'Notifications',
        icon: Icons.notifications_none,
      ),
      GlassCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            _NotificationToggle(
              prefsKey: 'notifications_push',
              icon: Icons.notifications_active_outlined,
              title: 'Push notifications',
              subtitle: 'Receive alerts on this device',
              userId: _currentUser?.id,

              onChanged: _notificationChanged('notifications_push'),
            ),
            _buildDivider(context),
            _NotificationToggle(
              prefsKey: 'notifications_chat',
              icon: Icons.chat_bubble_outline,
              title: 'Chat notifications',
              subtitle: 'New messages from your partner',
              userId: _currentUser?.id,

              onChanged: _notificationChanged('notifications_chat'),
            ),
            _buildDivider(context),
            _NotificationToggle(
              prefsKey: 'notifications_memory',
              icon: Icons.photo_library_outlined,
              title: 'Memory notifications',
              subtitle: 'New shared memories and moments',
              userId: _currentUser?.id,

              onChanged: _notificationChanged('notifications_memory'),
            ),
            _buildDivider(context),
            _NotificationToggle(
              prefsKey: 'notifications_general',
              icon: Icons.campaign_outlined,
              title: 'General notifications',
              subtitle: 'Announcements and app updates',
              userId: _currentUser?.id,

              onChanged: _notificationChanged('notifications_general'),
            ),
            _buildDivider(context),
            _NotificationToggle(
              prefsKey: 'notifications_sound',
              icon: Icons.volume_up_outlined,
              title: 'Sound',
              subtitle: 'Play a sound for notifications',
              userId: _currentUser?.id,

              onChanged: _notificationChanged('notifications_sound'),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildPrivacySection() {
    return [
      const _SettingsSection(
        title: 'Privacy',
        icon: Icons.privacy_tip_outlined,
      ),
      GlassCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            _SettingsItem(
              icon: Icons.location_on_outlined,
              title: 'Location sharing',
              subtitle: widget.locationSharingActive
                  ? 'Your partner can see your live location'
                  : 'Location sharing is currently off',
              trailing: _StatusChip(active: widget.locationSharingActive),
            ),
            _buildPrivacyNote(
              context,
              'When enabled, your live location is visible to your paired '
                  'partner only. You can pause or revoke access at any time.',
            ),
            _buildDivider(context),
            _SettingsItem(
              icon: Icons.manage_search_outlined,
              title: 'Manage location sharing',
              subtitle: 'Review consent and sharing duration',
              trailing: _buildChevron(context),
              onTap: widget.onLocationSharingTap,
            ),
            _buildPrivacyNote(
              context,
              'Location sharing is always opt-in and expires automatically '
                  'when it is turned off. Either partner can revoke consent '
                  'at any time.',
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    ];
  }

  Widget _buildPrivacyNote(BuildContext context, String text) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(70, 0, 16, 12),
      child: Text(
        text,
        style: TogetherTypography.bodySmall.copyWith(
          color: isDark
              ? TogetherColors.darkTextSecondary
              : TogetherColors.lightTextSecondary,
        ),
      ),
    );
  }

  List<Widget> _buildSecuritySection(BuildContext context) {
    final accountSubtitle = _currentUser?.email ??
        'Your account is protected with secure authentication';
    return [
      const _SettingsSection(
        title: 'Security',
        icon: Icons.shield_outlined,
      ),
      GlassCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            _SettingsItem(
              icon: Icons.verified_user_outlined,
              title: 'Account security',
              subtitle: accountSubtitle,
              trailing: const _ProtectedChip(),
            ),
            _buildDivider(context),
            _SettingsItem(
              icon: Icons.logout,
              title: 'Sign out',
              subtitle: 'End your current session on this device',
              trailing: _buildChevron(context),
              onTap: _confirmSignOut,
            ),
            if (widget.isPaired) ...[
              _buildDivider(context),
              _SettingsItem(
                icon: Icons.link_off,
                title: 'Disconnect from partner',
                subtitle: 'Unlink accounts and stop sharing data',
                trailing: _buildChevron(context),
                onTap: _confirmDisconnect,
              ),
            ] else ...[
              _buildDivider(context),
              _SettingsItem(
                icon: Icons.link,
                title: 'Pair with your partner',
                subtitle: 'Invite your partner to start sharing',
                trailing: _buildChevron(context),
                onTap: widget.onPairing,
              ),
            ],
            const SizedBox(height: 4),
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildAboutSection(BuildContext context) {
    return [
      const _SettingsSection(
        title: 'About',
        icon: Icons.info_outline,
      ),
      GlassCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            const _SettingsItem(
              icon: Icons.favorite_border,
              title: 'Together V3',
              subtitle: 'A private space for the two of you',
            ),
            _buildDivider(context),
            _SettingsItem(
              icon: Icons.new_releases_outlined,
              title: 'Version',
              subtitle: 'Current app version',
              trailing: Text(
                _appVersion,
                style: TogetherTypography.bodyMedium.copyWith(
                  color: TogetherColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _buildDivider(context),
            _SettingsItem(
              icon: Icons.privacy_tip_outlined,
              title: 'Privacy policy',
              subtitle: 'How we handle your data',
              trailing: _buildChevron(context),
              onTap: () => _showInfoDialog(
                title: 'Privacy policy',
                message:
                    'Together only collects the information needed to connect '
                    'you with your partner: your account details, shared '
                    'messages, memories, and - only with your explicit consent '
                    '- your live location. You can export or delete your data '
                    'at any time by contacting support.',
              ),
            ),
            _buildDivider(context),
            _SettingsItem(
              icon: Icons.description_outlined,
              title: 'Terms of service',
              subtitle: 'Rules for using Together',
              trailing: _buildChevron(context),
              onTap: () => _showInfoDialog(
                title: 'Terms of service',
                message:
                    'By using Together, you agree to treat your partner and '
                    'their data with respect. You are responsible for the '
                    'content you share and may not use the service for '
                    'harassment or unlawful purposes. Accounts that violate '
                    'these terms may be suspended.',
              ),
            ),
            _buildDivider(context),
            _SettingsItem(
              icon: Icons.help_outline,
              title: 'Help and support',
              subtitle: 'Get help with your account',
              trailing: _buildChevron(context),
              onTap: () => _showInfoDialog(
                title: 'Help and support',
                message:
                    'Having trouble? Check that notifications are enabled in '
                    'your device settings, that location permissions are '
                    'granted, and that you are both paired. If you still need '
                    'help, contact support from the Together V3 app store '
                    'listing.',
              ),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    ];
  }

  Widget _buildFooter(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Text(
      'Together V3 - Made for two',
      textAlign: TextAlign.center,
      style: TogetherTypography.bodySmall.copyWith(
        color: isDark
            ? TogetherColors.darkTextSecondary
            : TogetherColors.lightTextSecondary,
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.icon,
  });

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
              color: isDark ? TogetherColors.darkText : TogetherColors.lightText,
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
    final textColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;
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
              borderRadius:
                  BorderRadius.circular(TogetherGlass.radiusSmall),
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
                  style: TogetherTypography.titleSmall
                      .copyWith(color: textColor),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TogetherTypography.bodySmall
                        .copyWith(color: secondary),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            trailing!,
          ],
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

class _ThemeOptionItem extends StatelessWidget {
  const _ThemeOptionItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;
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
                    borderRadius:
                        BorderRadius.circular(TogetherGlass.radiusSmall),
                  ),
                  child: Icon(icon, size: 20, color: TogetherColors.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TogetherTypography.titleSmall
                            .copyWith(color: textColor),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TogetherTypography.bodySmall
                            .copyWith(color: secondary),
                      ),
                    ],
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
                      color: isSelected
                          ? TogetherColors.primary
                          : borderColor,
                      width: 2,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(
                          Icons.check,
                          size: 14,
                          color: Colors.white,
                        )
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

class _NotificationToggle extends StatefulWidget {
  const _NotificationToggle({
    required this.prefsKey,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.userId,
    this.onChanged,
  });

  final String prefsKey;
  final String title;
  final String subtitle;
  final IconData icon;
  final String? userId;
  final ValueChanged<bool>? onChanged;

  @override
  State<_NotificationToggle> createState() => _NotificationToggleState();
}

class _NotificationToggleState extends State<_NotificationToggle> {
  bool _value = true;

  @override
  void initState() {
    super.initState();
    _value = true;
    _loadPreference();
  }

  Future<void> _loadPreference() async {
    bool stored = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      stored = prefs.getBool(widget.prefsKey) ?? true;
    } catch (_) {
      stored = true;
    }
    if (widget.userId != null) {
      try {
        final row = await Supabase.instance.client
            .from('profiles')
            .select('notification_preferences')
            .eq('id', widget.userId!)
            .maybeSingle();
        final prefs = row?['notification_preferences'];
        if (prefs is Map && prefs[widget.prefsKey] is bool) {
          stored = prefs[widget.prefsKey] as bool;
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _value = stored);
  }

  Future<void> _handleChanged(bool value) async {
    setState(() => _value = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(widget.prefsKey, value);
    } catch (_) {
      if (mounted) setState(() => _value = !value);
      return;
    }
    if (widget.userId != null) {
      try {
        final row = await Supabase.instance.client
            .from('profiles')
            .select('notification_preferences')
            .eq('id', widget.userId!)
            .maybeSingle();
        final existing = (row?['notification_preferences'] is Map)
            ? Map<String, dynamic>.from(row!['notification_preferences'] as Map)
            : <String, dynamic>{};
        existing[widget.prefsKey] = value;
        await Supabase.instance.client
            .from('profiles')
            .update({'notification_preferences': existing})
            .eq('id', widget.userId!);
      } catch (error) {
        // Backend failed — roll back local state and SharedPreferences,
        // show error so the save is not falsely reported as successful.
        if (mounted) {
          setState(() => _value = !value);
          // Grab the messenger before the next await so a closed screen
          // cannot make us touch a disposed BuildContext.
          final messenger = ScaffoldMessenger.of(context);
          try {
            final rollbackPrefs = await SharedPreferences.getInstance();
            await rollbackPrefs.setBool(widget.prefsKey, !value);
          } catch (_) {}
          messenger.showSnackBar(
            SnackBar(
              content: const Text(
                'Failed to save notification preference. Please try again.',
              ),
            ),
          );
        }
        return;
      }
    }
    widget.onChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsItem(
      icon: widget.icon,
      title: widget.title,
      subtitle: widget.subtitle,
      trailing: Switch(
        value: _value,
        onChanged: _handleChanged,
        activeThumbColor: TogetherColors.primary,
      ),
    );
  }
}

class _ThemePreviewIndicator extends StatelessWidget {
  const _ThemePreviewIndicator({
    required this.mode,
    required this.isDarkMode,
  });

  final ThemeModeOption mode;
  final bool isDarkMode;

  @override
  Widget build(BuildContext context) {
    final isDark = isDarkMode;
    final textColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;
    final label = switch (mode) {
      ThemeModeOption.system => 'Following your device appearance',
      ThemeModeOption.light => 'Light appearance enabled',
      ThemeModeOption.dark => 'Dark appearance enabled',
    };

    return AnimatedContainer(
      duration: TogetherMotion.getDuration(context, TogetherMotion.medium),
      curve: TogetherMotion.standard,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: isDark
            ? TogetherColors.darkGradient
            : TogetherColors.lightGradient,
        borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
        border: Border.all(
          color: isDark ? TogetherColors.darkBorder : TogetherColors.lightBorder,
        ),
      ),
      child: Row(
        children: [
          Icon(
            mode == ThemeModeOption.dark
                ? Icons.dark_mode_outlined
                : Icons.light_mode_outlined,
            size: 18,
            color: TogetherColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Theme preview',
                  style: TogetherTypography.labelLarge.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TogetherTypography.bodySmall
                      .copyWith(color: secondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? TogetherColors.success : TogetherColors.offline;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            active ? 'Active' : 'Inactive',
            style: TogetherTypography.labelSmall.copyWith(
              color: active
                  ? color
                  : isDark
                      ? TogetherColors.darkTextSecondary
                      : TogetherColors.lightTextSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProtectedChip extends StatelessWidget {
  const _ProtectedChip();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.lock_outline,
          size: 14,
          color: TogetherColors.success,
        ),
        const SizedBox(width: 4),
        Text(
          'Protected',
          style: TogetherTypography.labelSmall.copyWith(
            color: TogetherColors.success,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ConfirmationDialog extends StatelessWidget {
  const _ConfirmationDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.cancelLabel = 'Cancel',
    this.isDestructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool isDestructive;

  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    String cancelLabel = 'Cancel',
    bool isDestructive = false,
  }) {
    return showDialog<bool>(
      context: context,
      barrierColor: const Color(0x99000000),
      builder: (_) => _ConfirmationDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        isDestructive: isDestructive,
      ),
    ).then((value) => value ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;
    final accentColor =
        isDestructive ? TogetherColors.error : TogetherColors.primary;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: TogetherGlass.adaptive(
        context: context,
        blur: TogetherGlass.blurStrong,
        opacity: TogetherGlass.opacityStrong,
        radius: TogetherGlass.radiusLarge,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isDestructive
                    ? Icons.warning_amber_rounded
                    : Icons.logout,
                color: accentColor,
                size: 24,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TogetherTypography.titleLarge.copyWith(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TogetherTypography.bodyMedium.copyWith(
                color: secondary,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: GlassButton(
                    onPressed: () =>
                        Navigator.of(context).pop(false),
                    variant: GlassButtonVariant.secondary,
                    size: GlassButtonSize.small,
                    child: Text(cancelLabel),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GlassButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    variant: isDestructive
                        ? GlassButtonVariant.destructive
                        : GlassButtonVariant.primary,
                    size: GlassButtonSize.small,
                    child: Text(confirmLabel),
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

class _InfoDialog extends StatelessWidget {
  const _InfoDialog({
    required this.title,
    required this.message,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? TogetherColors.darkText : TogetherColors.lightText;
    final secondary = isDark
        ? TogetherColors.darkTextSecondary
        : TogetherColors.lightTextSecondary;

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: TogetherGlass.adaptive(
        context: context,
        blur: TogetherGlass.blurStrong,
        opacity: TogetherGlass.opacityStrong,
        radius: TogetherGlass.radiusLarge,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: TogetherColors.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.info_outline,
                color: TogetherColors.primary,
                size: 24,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TogetherTypography.titleLarge.copyWith(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TogetherTypography.bodyMedium.copyWith(
                color: secondary,
              ),
            ),
            const SizedBox(height: 24),
            GlassButton(
              onPressed: () => Navigator.of(context).pop(),
              variant: GlassButtonVariant.primary,
              size: GlassButtonSize.medium,
              expanded: true,
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }
}
