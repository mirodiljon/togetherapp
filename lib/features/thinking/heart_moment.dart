import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/localization.dart';
import '../../core/phone.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_motion.dart';

/// The partner thought of this person: the phone beats like a heart, and a
/// heart shows over whatever is open. It takes no touches and goes by itself.
void showHeartMoment(BuildContext context, {required String partnerName}) {
  unawaited(Phone.heartbeat());
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) =>
        _HeartMoment(partnerName: partnerName, onDone: () => entry.remove()),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
}

class _HeartMoment extends StatefulWidget {
  const _HeartMoment({required this.partnerName, required this.onDone});

  final String partnerName;
  final VoidCallback onDone;

  @override
  State<_HeartMoment> createState() => _HeartMomentState();
}

class _HeartMomentState extends State<_HeartMoment>
    with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
    // It has to stay long enough to read, also with animations switched off.
    animationBehavior: AnimationBehavior.preserve,
  );

  static final _opacity = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 10),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 72),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 18),
  ]);

  static final _beat = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 0.6, end: 1.15), weight: 14),
    TweenSequenceItem(tween: Tween(begin: 1.15, end: 0.95), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 0.95, end: 1.1), weight: 10),
    TweenSequenceItem(tween: Tween(begin: 1.1, end: 1.0), weight: 14),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 52),
  ]);

  @override
  void initState() {
    super.initState();
    _time.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = TogetherMotion.shouldReduceMotion(context);
    final colors = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: Center(
        child: FadeTransition(
          opacity: _opacity.animate(_time),
          child: Material(
            color: colors.surface.withValues(alpha: 0.96),
            elevation: 8,
            shadowColor: TogetherColors.primary.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ScaleTransition(
                      scale: still
                          ? const AlwaysStoppedAnimation(1)
                          : _beat.animate(_time),
                      child: const Icon(
                        Icons.favorite_rounded,
                        size: 84,
                        color: TogetherColors.accent,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        tr(
                          context,
                          uz: '${widget.partnerName} sizni o‘yladi',
                          en: '${widget.partnerName} is thinking of you',
                        ),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w700,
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
}
