import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_motion.dart';

/// One tap makes the partner's phone vibrate.
class ThinkingButton extends StatefulWidget {
  const ThinkingButton({
    super.key,
    required this.partnerName,
    required this.onSend,
  });

  /// The server refuses a second one within this time, so the button waits too.
  static const pause = Duration(seconds: 30);

  final String partnerName;
  final Future<void> Function() onSend;

  @override
  State<ThinkingButton> createState() => _ThinkingButtonState();
}

class _ThinkingButtonState extends State<ThinkingButton> {
  bool _sending = false;
  Timer? _pause;

  bool get _sent => _pause != null;

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    unawaited(HapticFeedback.lightImpact());
    try {
      await widget.onSend();
      if (!mounted) return;
      _pause = Timer(ThinkingButton.pause, () {
        if (mounted) setState(() => _pause = null);
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(friendlyError(context, error))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const color = TogetherColors.accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: const StadiumBorder(),
          side: BorderSide(color: color.withValues(alpha: 0.5)),
          backgroundColor: color.withValues(alpha: 0.12),
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          disabledForegroundColor: Theme.of(context).colorScheme.onSurface,
        ),
        onPressed: _sending || _sent ? null : _send,
        icon: AnimatedScale(
          scale: _sending ? 1.3 : 1,
          duration: TogetherMotion.getDuration(context, TogetherMotion.slow),
          child: Icon(
            _sent ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: color,
          ),
        ),
        label: Text(
          _sent
              ? tr(
                  context,
                  uz: '${widget.partnerName} biladi',
                  en: '${widget.partnerName} knows',
                )
              : tr(context, uz: 'Seni o‘yladim', en: 'Thinking of you'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
