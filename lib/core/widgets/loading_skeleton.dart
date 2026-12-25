import 'package:flutter/material.dart';

import '../theme/together_colors.dart';
import '../theme/together_glass.dart';
import 'glass_loading.dart';

class HomeLoadingSkeleton extends StatelessWidget {
  const HomeLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background =
        isDark ? TogetherColors.darkBackground : TogetherColors.lightBackground;

    return ColoredBox(
      color: background,
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _AppBarSkeleton(),
              const SizedBox(height: 24),
              const CoupleCardSkeleton(),
              const SizedBox(height: 24),
              const _SectionTitleSkeleton(),
              const SizedBox(height: 16),
              const _FeatureGridSkeleton(),
            ],
          ),
        ),
      ),
    );
  }
}

class CoupleCardSkeleton extends StatelessWidget {
  const CoupleCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return GlassShimmer(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(TogetherGlass.radiusLarge),
          border: Border.all(
            color: TogetherColors.primary.withValues(alpha: 0.12),
          ),
        ),
        child: Row(
          children: [
            const _SkeletonCircle(size: 56),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  _SkeletonBox(width: 120, height: 16),
                  SizedBox(height: 10),
                  _SkeletonBox(width: 80, height: 12),
                ],
              ),
            ),
            const SizedBox(width: 12),
            const _SkeletonCircle(size: 56),
          ],
        ),
      ),
    );
  }
}

class FeatureCardSkeleton extends StatelessWidget {
  const FeatureCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return GlassShimmer(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(TogetherGlass.radiusMedium),
          border: Border.all(
            color: TogetherColors.primary.withValues(alpha: 0.12),
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            _SkeletonBox(
              width: 40,
              height: 40,
              radius: TogetherGlass.radiusSmall,
            ),
            SizedBox(height: 16),
            _SkeletonBox(width: double.infinity, height: 14),
            SizedBox(height: 8),
            _SkeletonBox(width: 72, height: 12),
          ],
        ),
      ),
    );
  }
}

class _AppBarSkeleton extends StatelessWidget {
  const _AppBarSkeleton();

  @override
  Widget build(BuildContext context) {
    return GlassShimmer(
      child: Row(
        children: [
          const _SkeletonCircle(size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                _SkeletonBox(width: 140, height: 18),
                SizedBox(height: 8),
                _SkeletonBox(width: 100, height: 12),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const _SkeletonBox(
            width: 36,
            height: 36,
            radius: TogetherGlass.radiusSmall,
          ),
        ],
      ),
    );
  }
}

class _SectionTitleSkeleton extends StatelessWidget {
  const _SectionTitleSkeleton();

  @override
  Widget build(BuildContext context) {
    return const GlassShimmer(
      child: _SkeletonBox(width: 160, height: 18),
    );
  }
}

class _FeatureGridSkeleton extends StatelessWidget {
  const _FeatureGridSkeleton();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: List.generate(
            6,
            (_) => SizedBox(
              width: itemWidth,
              height: 140,
              child: const FeatureCardSkeleton(),
            ),
          ),
        );
      },
    );
  }
}

class _SkeletonBox extends StatelessWidget {
  const _SkeletonBox({
    required this.width,
    required this.height,
    this.radius = 8,
  });

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? Colors.grey[850]! : Colors.grey[300]!;
    final tint = TogetherColors.primary.withValues(alpha: isDark ? 0.12 : 0.08);

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: Color.alphaBlend(tint, baseColor),
      ),
    );
  }
}

class _SkeletonCircle extends StatelessWidget {
  const _SkeletonCircle({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? Colors.grey[850]! : Colors.grey[300]!;
    final tint = TogetherColors.primary.withValues(alpha: isDark ? 0.12 : 0.08);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color.alphaBlend(tint, baseColor),
      ),
    );
  }
}
