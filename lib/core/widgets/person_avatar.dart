import 'package:flutter/material.dart';

import '../theme/together_colors.dart';

/// Loads a photo at the size it is shown in. A phone photo decoded at full size
/// takes tens of megabytes of memory, for a circle of 44 points.
ImageProvider<Object> sizedNetworkImage(
  BuildContext context,
  String url,
  double size,
) {
  final pixels = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
  return ResizeImage(
    NetworkImage(url),
    width: pixels,
    height: pixels,
    policy: ResizeImagePolicy.fit,
  );
}

/// A round photo, or the first letter of the name while there is none.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.url,
    required this.name,
    this.radius = 22,
  });

  final String? url;
  final String? name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final url = this.url;
    final hasPhoto = url != null && url.isNotEmpty;
    final trimmed = name?.trim() ?? '';
    final Widget fallback = trimmed.isEmpty
        ? Icon(
            Icons.person_rounded,
            size: radius,
            color: TogetherColors.primary,
          )
        : Text(
            trimmed.characters.first.toUpperCase(),
            style: TextStyle(
              fontSize: radius * 0.8,
              fontWeight: FontWeight.w700,
              color: TogetherColors.primary,
            ),
            textScaler: TextScaler.noScaling,
          );
    return CircleAvatar(
      radius: radius,
      backgroundColor: Color.alphaBlend(
        TogetherColors.primary.withValues(alpha: 0.16),
        Theme.of(context).colorScheme.surface,
      ),
      // Drawn over the letter, so a slow or broken link leaves the letter.
      foregroundImage: hasPhoto
          ? sizedNetworkImage(context, url, radius * 3)
          : null,
      onForegroundImageError: hasPhoto ? (_, _) {} : null,
      child: fallback,
    );
  }
}
