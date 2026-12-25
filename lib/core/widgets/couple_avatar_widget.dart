import 'package:flutter/material.dart';
import '../theme/together_colors.dart';
import '../theme/together_glass.dart';

class CoupleAvatarWidget extends StatelessWidget {
  const CoupleAvatarWidget({
    super.key,
    this.userAvatarUrl,
    this.partnerAvatarUrl,
    this.partnerName,
    this.partnerOnline,
    this.size = 80,
    this.onTap,
  });

  final String? userAvatarUrl;
  final String? partnerAvatarUrl;
  final String? partnerName;
  final bool? partnerOnline;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final avatarRadius = size / 2;
    final offset = size * 0.35;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: size + offset,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              child: _buildAvatar(
                avatarUrl: userAvatarUrl,
                radius: avatarRadius,
                isUser: true,
              ),
            ),
            Positioned(
              left: offset,
              child: _buildAvatar(
                avatarUrl: partnerAvatarUrl,
                radius: avatarRadius,
                isUser: false,
              ),
            ),
            Positioned(
              left: offset - 8,
              top: avatarRadius - 10,
              child: _buildHeartBadge(),
            ),
            if (partnerOnline == true)
              Positioned(
                left: offset + size - 14,
                top: size - 14,
                child: _buildOnlineIndicator(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatar({
    required String? avatarUrl,
    required double radius,
    required bool isUser,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: TogetherColors.primaryGradient,
        border: Border.all(
          color: TogetherColors.primary,
          width: 2,
        ),
        boxShadow: TogetherGlass.shadowMedium,
      ),
      child: CircleAvatar(
        radius: radius - 2,
        backgroundColor: TogetherColors.primary.withValues(alpha: 0.12),
        backgroundImage: avatarUrl != null && avatarUrl.isNotEmpty
            ? NetworkImage(avatarUrl)
            : null,
        child: avatarUrl == null || avatarUrl.isEmpty
            ? Icon(
                Icons.person_rounded,
                size: radius,
                color: TogetherColors.primary,
              )
            : null,
      ),
    );
  }

  Widget _buildHeartBadge() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: TogetherColors.accent,
        shape: BoxShape.circle,
        border: Border.all(
          color: TogetherColors.lightSurface,
          width: 2,
        ),
        boxShadow: TogetherGlass.shadowSubtle,
      ),
      child: Icon(
        Icons.favorite_rounded,
        size: 14,
        color: TogetherColors.lightSurface,
      ),
    );
  }

  Widget _buildOnlineIndicator() {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: TogetherColors.online,
        shape: BoxShape.circle,
        border: Border.all(
          color: TogetherColors.lightSurface,
          width: 2,
        ),
      ),
    );
  }
}
