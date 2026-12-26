import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_glass.dart';
import '../../core/theme/together_typography.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/person_avatar.dart';

/// The person's own details, their partner, and the way out.
class ProfileV3Screen extends StatelessWidget {
  const ProfileV3Screen({
    super.key,
    required this.profile,
    required this.email,
    required this.avatarUrl,
    required this.partnerProfile,
    required this.partnerAvatarUrl,
    required this.pairedSince,
    required this.togetherDays,
    required this.onRefresh,
    required this.onEditProfile,
    required this.onSettings,
    required this.onPair,
    this.pairEnded = false,
    required this.onDisconnect,
    required this.onSignOut,
  });

  /// Rows of the `profiles` table.
  final Map<String, dynamic>? profile;
  final Map<String, dynamic>? partnerProfile;
  final String? email;
  final String? avatarUrl;
  final String? partnerAvatarUrl;
  final DateTime? pairedSince;
  final int togetherDays;
  final RefreshCallback onRefresh;
  final VoidCallback onEditProfile;
  final VoidCallback onSettings;
  final VoidCallback onPair;
  final bool pairEnded;
  final VoidCallback onDisconnect;
  final VoidCallback onSignOut;

  static String _text(Map<String, dynamic>? row, String key) =>
      row?[key]?.toString().trim() ?? '';

  @override
  Widget build(BuildContext context) {
    final partner = partnerProfile;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, uz: 'Profilim', en: 'My profile')),
        actions: [
          IconButton(
            tooltip: tr(context, uz: 'Sozlamalar', en: 'Settings'),
            onPressed: onSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: onRefresh,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _header(context),
                  const SizedBox(height: 16),
                  if (partner == null)
                    UnpairedEmptyState(onPair: onPair, pairEnded: pairEnded)
                  else
                    _partnerCard(context, partner),
                  const SizedBox(height: 16),
                  _details(context),
                  const SizedBox(height: 24),
                  GlassButton(
                    variant: GlassButtonVariant.secondary,
                    expanded: true,
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    onPressed: onSignOut,
                    child: Text(
                      tr(context, uz: 'Hisobdan chiqish', en: 'Sign out'),
                    ),
                  ),
                  if (partner != null)
                    TextButton(
                      onPressed: onDisconnect,
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      child: Text(
                        tr(context, uz: 'Juftlikni uzish', en: 'End the pair'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final name = _text(profile, 'display_name');
    final emoji = _text(profile, 'emoji_status');
    final bio = _text(profile, 'bio');
    final shownName = name.isEmpty
        ? tr(context, uz: 'Ismingizni yozing', en: 'Add your name')
        : name;
    return GlassCard(
      padding: const EdgeInsets.all(20),
      radius: TogetherGlass.radiusLarge,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            _AvatarWithRing(url: avatarUrl, name: name, radius: 56),
            const SizedBox(height: 14),
            Text(
              emoji.isEmpty ? shownName : '$emoji $shownName',
              textAlign: TextAlign.center,
              style: TogetherTypography.headlineSmall.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (bio.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                bio,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ],
            const SizedBox(height: 16),
            GlassButton(
              variant: GlassButtonVariant.secondary,
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: onEditProfile,
              child: Text(tr(context, uz: 'Tahrirlash', en: 'Edit')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _partnerCard(BuildContext context, Map<String, dynamic> partner) {
    final theme = Theme.of(context);
    final name = _text(partner, 'display_name');
    final emoji = _text(partner, 'emoji_status');
    final bio = _text(partner, 'bio');
    final since = pairedSince;
    final shownName = name.isEmpty
        ? tr(context, uz: 'Juftingiz', en: 'Your partner')
        : name;
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            icon: Icons.favorite_rounded,
            text: tr(context, uz: 'Juftingiz', en: 'Your partner'),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _AvatarWithRing(url: partnerAvatarUrl, name: name, radius: 32),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      emoji.isEmpty ? shownName : '$emoji $shownName',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (bio.isNotEmpty)
                      Text(
                        bio,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (since != null) ...[
            const Divider(height: 28),
            Text(
              tr(
                context,
                uz:
                    '$togetherDays kun birga, '
                    '${DateFormat('dd.MM.yyyy').format(since)} dan beri',
                en:
                    '$togetherDays days together, since '
                    '${DateFormat('dd.MM.yyyy').format(since)}',
              ),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: TogetherColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _details(BuildContext context) {
    final phone = _text(profile, 'phone_number');
    final empty = tr(context, uz: 'Kiritilmagan', en: 'Not added');
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            icon: Icons.badge_outlined,
            text: tr(context, uz: 'Ma’lumotlarim', en: 'My details'),
          ),
          const SizedBox(height: 6),
          _DetailRow(
            icon: Icons.mail_outline_rounded,
            label: tr(context, uz: 'Email', en: 'Email'),
            value: email ?? empty,
          ),
          _DetailRow(
            icon: Icons.phone_outlined,
            label: tr(context, uz: 'Telefon', en: 'Phone'),
            value: phone.isEmpty ? empty : phone,
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: TogetherColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodySmall),
                Text(value, style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AvatarWithRing extends StatelessWidget {
  const _AvatarWithRing({
    required this.url,
    required this.name,
    required this.radius,
  });

  static const _ring = 3.0;

  final String? url;
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _GradientRingPainter(width: _ring),
      child: Padding(
        padding: const EdgeInsets.all(_ring + 2),
        child: PersonAvatar(url: url, name: name, radius: radius - _ring - 2),
      ),
    );
  }
}

class _GradientRingPainter extends CustomPainter {
  const _GradientRingPainter({required this.width});

  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawCircle(
      bounds.center,
      size.shortestSide / 2 - width / 2,
      Paint()
        ..shader = const SweepGradient(
          colors: [
            TogetherColors.primary,
            TogetherColors.accent,
            TogetherColors.primary,
          ],
          transform: GradientRotation(-math.pi / 2),
        ).createShader(bounds)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  @override
  bool shouldRepaint(_GradientRingPainter oldDelegate) =>
      oldDelegate.width != width;
}
