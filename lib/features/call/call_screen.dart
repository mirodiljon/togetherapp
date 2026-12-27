import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/widgets/person_avatar.dart';
import 'call_controller.dart';

/// The full-screen call view. It shows over everything while a call is on, and
/// clears itself when the call ends. Works in light and dark, and leans on
/// plain icons and words so a screen reader can follow it.
class CallScreen extends StatefulWidget {
  const CallScreen({
    super.key,
    required this.controller,
    required this.partnerAvatarUrl,
  });

  final CallController controller;
  final String partnerAvatarUrl;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onCall);
    _syncTicker();
  }

  @override
  void didUpdateWidget(CallScreen old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onCall);
      widget.controller.addListener(_onCall);
    }
  }

  void _onCall() {
    _syncTicker();
    if (mounted) setState(() {});
  }

  // The seconds only need to tick while talking.
  void _syncTicker() {
    final active = widget.controller.phase == CallPhase.active;
    if (active && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!active) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    widget.controller.removeListener(_onCall);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final call = widget.controller;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final name =
        call.peerName ?? tr(context, uz: 'Juftingiz', en: 'Your partner');
    final onColor = Colors.white;

    return Material(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [Color(0xFF241F3A), Color(0xFF14131B)]
                : const [Color(0xFF8B78D6), Color(0xFF6A5AB0)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: Column(
              children: [
                const Spacer(flex: 2),
                _Avatar(url: widget.partnerAvatarUrl, name: name),
                const SizedBox(height: 24),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _status(context, call),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: onColor.withValues(alpha: 0.85),
                      fontSize: 16,
                    ),
                  ),
                ),
                const Spacer(flex: 3),
                _controls(context, call, onColor),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _status(BuildContext context, CallController call) {
    switch (call.phase) {
      case CallPhase.outgoing:
        return tr(context, uz: 'Chaqirilmoqda…', en: 'Calling…');
      case CallPhase.incoming:
        return tr(context, uz: 'Qo‘ng‘iroq qilmoqda', en: 'Incoming call');
      case CallPhase.connecting:
        return tr(context, uz: 'Ulanmoqda…', en: 'Connecting…');
      case CallPhase.active:
        return _elapsed(call.connectedAt);
      case CallPhase.ended:
        return _ended(context, call.endReason);
      case CallPhase.idle:
        return '';
    }
  }

  String _elapsed(DateTime? from) {
    if (from == null) return '00:00';
    final s = DateTime.now().difference(from).inSeconds;
    final mm = (s ~/ 60).toString().padLeft(2, '0');
    final ss = (s % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }

  String _ended(BuildContext context, CallEndReason? reason) {
    switch (reason) {
      case CallEndReason.declined:
        return tr(context, uz: 'Rad etildi', en: 'Declined');
      case CallEndReason.busy:
        return tr(context, uz: 'Band', en: 'Busy');
      case CallEndReason.noAnswer:
        return tr(context, uz: 'Javob bo‘lmadi', en: 'No answer');
      case CallEndReason.failed:
        return tr(context, uz: 'Ulanib bo‘lmadi', en: 'Couldn’t connect');
      case CallEndReason.cancelled:
      case CallEndReason.hungUp:
      case null:
        return tr(context, uz: 'Qo‘ng‘iroq tugadi', en: 'Call ended');
    }
  }

  Widget _controls(BuildContext context, CallController call, Color onColor) {
    switch (call.phase) {
      case CallPhase.incoming:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _RoundButton(
              icon: Icons.call_end_rounded,
              color: TogetherColors.error,
              label: tr(context, uz: 'Rad etish', en: 'Decline'),
              onTap: call.decline,
            ),
            _RoundButton(
              icon: Icons.call_rounded,
              color: TogetherColors.success,
              label: tr(context, uz: 'Javob berish', en: 'Answer'),
              onTap: call.accept,
            ),
          ],
        );
      case CallPhase.outgoing:
        return _RoundButton(
          icon: Icons.call_end_rounded,
          color: TogetherColors.error,
          label: tr(context, uz: 'Bekor qilish', en: 'Cancel'),
          onTap: call.hangUp,
        );
      case CallPhase.connecting:
      case CallPhase.active:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _RoundButton(
              icon: call.muted
                  ? Icons.mic_off_rounded
                  : Icons.mic_rounded,
              color: Colors.white.withValues(alpha: 0.22),
              iconColor: onColor,
              selected: call.muted,
              label: tr(context, uz: 'Ovozsiz', en: 'Mute'),
              onTap: call.toggleMute,
            ),
            _RoundButton(
              icon: Icons.call_end_rounded,
              color: TogetherColors.error,
              label: tr(context, uz: 'Tugatish', en: 'End'),
              onTap: call.hangUp,
            ),
            _RoundButton(
              icon: call.speaker
                  ? Icons.volume_up_rounded
                  : Icons.volume_down_rounded,
              color: Colors.white.withValues(alpha: 0.22),
              iconColor: onColor,
              selected: call.speaker,
              label: tr(context, uz: 'Karnay', en: 'Speaker'),
              onTap: () => unawaited(call.toggleSpeaker()),
            ),
          ],
        );
      case CallPhase.ended:
      case CallPhase.idle:
        return const SizedBox(height: 72);
    }
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.url, required this.name});

  final String url;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
          ),
        ],
      ),
      child: PersonAvatar(url: url, name: name, radius: 56),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.iconColor = Colors.white,
    this.selected = false,
  });

  final IconData icon;
  final Color color;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: label,
          child: Material(
            color: selected ? Colors.white : color,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Icon(
                  icon,
                  size: 30,
                  color: selected ? TogetherColors.primary : iconColor,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
