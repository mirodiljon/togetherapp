import 'package:flutter/material.dart';

import '../../../core/localization.dart';
import '../../../core/theme/together_typography.dart';
import '../chat_controller.dart';
import 'voice_player.dart';
import 'voice_recording.dart';

/// 0:07, 1:42.
String voiceLength(Duration duration) {
  final seconds = duration.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// A voice message inside its bubble.
class VoiceBubble extends StatelessWidget {
  const VoiceBubble({
    super.key,
    required this.message,
    required this.player,
    required this.foreground,
    required this.onPlay,
  });

  final ChatMessage message;
  final VoicePlayer player;
  final Color foreground;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final id = message.id;
    // A recording of half a second would otherwise read as 0:00.
    final length = message.duration < const Duration(seconds: 1)
        ? const Duration(seconds: 1)
        : message.duration;
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final playing = player.isPlaying(id);
        final current = player.isCurrent(id);
        final at = player.positionOf(id);
        final position = at > length ? length : at;
        return SizedBox(
          width: 232,
          child: Row(
            children: [
              SizedBox.square(
                dimension: 48,
                child: IconButton(
                  onPressed: message.isStored ? onPlay : null,
                  style: IconButton.styleFrom(
                    foregroundColor: foreground,
                    disabledForegroundColor: foreground.withValues(alpha: 0.5),
                    backgroundColor: foreground.withValues(alpha: 0.14),
                    disabledBackgroundColor: foreground.withValues(alpha: 0.08),
                  ),
                  tooltip: playing
                      ? tr(context, uz: 'To‘xtatib turish', en: 'Pause')
                      : tr(
                          context,
                          uz: 'Ovozli xabarni eshitish',
                          en: 'Play the voice message',
                        ),
                  icon: player.isLoading(id)
                      ? SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: foreground,
                          ),
                        )
                      : Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 3,
                    activeTrackColor: foreground,
                    inactiveTrackColor: foreground.withValues(alpha: 0.3),
                    disabledActiveTrackColor: foreground,
                    disabledInactiveTrackColor: foreground.withValues(
                      alpha: 0.3,
                    ),
                    thumbColor: foreground,
                    disabledThumbColor: foreground,
                    overlayColor: foreground.withValues(alpha: 0.12),
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 5,
                      disabledThumbRadius: 4,
                      elevation: 0,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 14,
                    ),
                  ),
                  child: Slider(
                    value: position.inMilliseconds.toDouble(),
                    max: length.inMilliseconds.toDouble(),
                    semanticFormatterCallback: (value) =>
                        voiceLength(Duration(milliseconds: value.round())),
                    onChanged: current && !player.isLoading(id)
                        ? (value) => player.seek(
                            id,
                            Duration(milliseconds: value.round()),
                          )
                        : null,
                  ),
                ),
              ),
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(34),
                child: Text(
                  voiceLength(current ? position : length),
                  textAlign: TextAlign.end,
                  style: TogetherTypography.labelMedium.copyWith(
                    color: foreground,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Takes the place of the text field while a voice message is made.
class VoiceBar extends StatelessWidget {
  const VoiceBar({
    super.key,
    required this.recording,
    required this.onDiscard,
    required this.onSend,
  });

  final VoiceRecording recording;
  final VoidCallback onDiscard;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final running = recording.state == VoiceState.recording;
    return Row(
      children: [
        IconButton(
          onPressed: onDiscard,
          icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
          tooltip: tr(context, uz: 'Yozuvni o‘chirish', en: 'Discard'),
        ),
        const SizedBox(width: 4),
        Semantics(
          liveRegion: true,
          label: running
              ? tr(context, uz: 'Ovoz yozilmoqda', en: 'Recording')
              : tr(context, uz: 'Yozuv tayyor', en: 'The recording is ready'),
          child: Icon(
            running ? Icons.fiber_manual_record_rounded : Icons.mic_rounded,
            size: running ? 14 : 20,
            color: running ? scheme.error : scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          voiceLength(recording.elapsed),
          style: TogetherTypography.bodyLarge.copyWith(
            color: scheme.onSurface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: running
              ? SizedBox(
                  height: 28,
                  child: CustomPaint(
                    painter: _LevelsPainter(recording.levels, scheme.primary),
                  ),
                )
              : Text(
                  tr(context, uz: 'Yuborishga tayyor', en: 'Ready to send'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TogetherTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
        ),
        const SizedBox(width: 4),
        IconButton.filled(
          onPressed: onSend,
          icon: const Icon(Icons.send_rounded, size: 20),
          tooltip: tr(context, uz: 'Yuborish', en: 'Send'),
        ),
      ],
    );
  }
}

/// Bars that move with the voice, the newest on the right.
class _LevelsPainter extends CustomPainter {
  _LevelsPainter(this.levels, this.color);

  static const _step = 6.0;

  final List<double> levels;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    var x = size.width - 2;
    for (final level in levels.reversed) {
      if (x < 2) return;
      final half = 1 + level * (size.height / 2 - 3);
      canvas.drawLine(
        Offset(x, size.height / 2 - half),
        Offset(x, size.height / 2 + half),
        paint,
      );
      x -= _step;
    }
  }

  @override
  bool shouldRepaint(_LevelsPainter old) =>
      old.levels != levels || old.color != color;
}
