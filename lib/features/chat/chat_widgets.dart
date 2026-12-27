import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_typography.dart';
import '../../core/widgets/person_avatar.dart';
import '../../core/widgets/photo_app_bar.dart';
import 'chat_controller.dart';
import 'voice/voice_player.dart';
import 'voice/voice_recording.dart';
import 'voice/voice_widgets.dart';

const _maxBubbleWidth = 420.0;

/// "Bugun", "Kecha" or the date.
String dayLabel(BuildContext context, DateTime day, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final date = DateUtils.dateOnly(day);
  final days = DateUtils.dateOnly(today).difference(date).inHours / 24;
  if (days.round() == 0) return tr(context, uz: 'Bugun', en: 'Today');
  if (days.round() == 1) return tr(context, uz: 'Kecha', en: 'Yesterday');
  return DateFormat(date.year == today.year ? 'dd.MM' : 'dd.MM.yyyy')
      .format(date);
}

class ChatHeader extends StatelessWidget {
  const ChatHeader({
    super.key,
    required this.partnerName,
    required this.partnerAvatarUrl,
    required this.partnerOnline,
    required this.partnerTyping,
    required this.importantOnly,
    required this.onBack,
    required this.onToggleImportant,
    this.onCall,
  });

  final String partnerName;
  final String partnerAvatarUrl;
  final bool partnerOnline;
  final bool partnerTyping;
  final bool importantOnly;
  final VoidCallback onBack;
  final VoidCallback onToggleImportant;

  /// Starts an audio call. Null when the call part is switched off.
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lively = partnerTyping || partnerOnline;
    return Material(
      color: scheme.surface,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded),
              tooltip: tr(context, uz: 'Orqaga', en: 'Back'),
            ),
            PersonAvatar(url: partnerAvatarUrl, name: partnerName, radius: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    partnerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TogetherTypography.titleMedium.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      partnerTyping
                          ? tr(context, uz: 'Yozmoqda…', en: 'Typing…')
                          : partnerOnline
                          ? tr(context, uz: 'Onlayn', en: 'Online')
                          : tr(context, uz: 'Oflayn', en: 'Offline'),
                      style: TogetherTypography.bodySmall.copyWith(
                        color: lively
                            ? _onlineText(context)
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (onCall != null)
              IconButton(
                onPressed: onCall,
                icon: const Icon(Icons.call_rounded),
                tooltip: tr(context, uz: 'Qo‘ng‘iroq', en: 'Call'),
              ),
            IconButton(
              onPressed: onToggleImportant,
              isSelected: importantOnly,
              icon: const Icon(Icons.star_border_rounded),
              selectedIcon: const Icon(
                Icons.star_rounded,
                color: TogetherColors.warning,
              ),
              tooltip: importantOnly
                  ? tr(context, uz: 'Hamma xabarlar', en: 'All messages')
                  : tr(context, uz: 'Muhim xabarlar', en: 'Important messages'),
            ),
          ],
        ),
      ),
    );
  }

  /// The brand green is too pale for small text on white.
  static Color _onlineText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? TogetherColors.online
      : const Color(0xFF1F7A54);
}

class DayDivider extends StatelessWidget {
  const DayDivider({super.key, required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          dayLabel(context, day),
          style: TogetherTypography.labelMedium.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.isDelivered,
    required this.isBusy,
    required this.linkFor,
    required this.onActions,
    required this.onOpenImage,
    required this.player,
    required this.onPlay,
  });

  final ChatMessage message;
  final bool isMine;
  final bool isDelivered;
  final bool isBusy;
  final Future<String?> Function(String path) linkFor;
  final VoidCallback onActions;
  final ValueChanged<String> onOpenImage;
  final VoicePlayer player;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final failed = message.state == MessageState.failed;
    final background = isMine
        ? const Color(0xFF6F5BC0) // White text on it passes 4.5:1.
        : scheme.surfaceContainerHighest;
    final foreground = isMine ? Colors.white : scheme.onSurface;
    final faint = foreground.withValues(alpha: isMine ? 0.85 : 0.72);
    const round = Radius.circular(18);
    const tight = Radius.circular(6);

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width * 0.78).clamp(
            0,
            _maxBubbleWidth,
          ),
        ),
        child: Column(
          crossAxisAlignment: isMine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Opacity(
              opacity: isBusy ? 0.5 : 1,
              child: Material(
                color: background,
                borderRadius: BorderRadius.only(
                  topLeft: round,
                  topRight: round,
                  bottomLeft: isMine ? round : tight,
                  bottomRight: isMine ? tight : round,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: failed ? onActions : null,
                  onLongPress: isBusy ? null : onActions,
                  child: Padding(
                    padding: message.isImage
                        ? const EdgeInsets.all(4)
                        : message.isVoice
                        ? const EdgeInsets.fromLTRB(8, 8, 14, 8)
                        : const EdgeInsets.fromLTRB(14, 10, 14, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _content(context, foreground),
                        const SizedBox(height: 4),
                        Padding(
                          padding: message.isImage
                              ? const EdgeInsets.fromLTRB(8, 0, 8, 4)
                              : EdgeInsets.zero,
                          child: _footer(context, faint),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (failed)
              Padding(
                padding: const EdgeInsets.only(top: 4, right: 4),
                child: Text(
                  tr(
                    context,
                    uz: 'Yuborilmadi. Bosib qayta urining.',
                    en: 'Not sent. Tap to try again.',
                  ),
                  style: TogetherTypography.bodySmall.copyWith(
                    color: scheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context, Color foreground) {
    final path = message.mediaPath;
    if (message.isImage && path != null) {
      return _BubbleImage(
        link: linkFor(path),
        foreground: foreground,
        onOpen: onOpenImage,
      );
    }
    if (message.isVoice) {
      return VoiceBubble(
        message: message,
        player: player,
        foreground: foreground,
        onPlay: onPlay,
      );
    }
    final text = message.text.isEmpty
        ? tr(
            context,
            uz: 'Bu turdagi xabar ochilmaydi',
            en: 'This kind of message can’t be opened',
          )
        : message.text;
    return Text(
      text,
      style: TogetherTypography.bodyLarge.copyWith(color: foreground),
    );
  }

  Widget _footer(BuildContext context, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (message.isImportant) ...[
          Icon(
            Icons.star_rounded,
            size: 14,
            color: isMine ? const Color(0xFFFFD98F) : const Color(0xFFB87514),
            semanticLabel: tr(context, uz: 'Muhim', en: 'Important'),
          ),
          const SizedBox(width: 4),
        ],
        Text(
          DateFormat.Hm().format(message.createdAt),
          style: TogetherTypography.labelSmall.copyWith(color: color),
        ),
        if (isMine) ...[
          const SizedBox(width: 4),
          _StateIcon(message: message, isDelivered: isDelivered, color: color),
        ],
      ],
    );
  }
}

class _StateIcon extends StatelessWidget {
  const _StateIcon({
    required this.message,
    required this.isDelivered,
    required this.color,
  });

  final ChatMessage message;
  final bool isDelivered;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (message.state) {
      MessageState.sending => (
        Icons.schedule_rounded,
        tr(context, uz: 'Yuborilmoqda', en: 'Sending'),
      ),
      MessageState.failed => (
        Icons.error_outline_rounded,
        tr(context, uz: 'Yuborilmadi', en: 'Not sent'),
      ),
      MessageState.stored when message.isRead => (
        Icons.done_all_rounded,
        tr(context, uz: 'O‘qildi', en: 'Read'),
      ),
      MessageState.stored when isDelivered => (
        Icons.done_all_rounded,
        tr(context, uz: 'Yetkazildi', en: 'Delivered'),
      ),
      MessageState.stored => (
        Icons.done_rounded,
        tr(context, uz: 'Yuborildi', en: 'Sent'),
      ),
    };
    return Icon(
      icon,
      size: 15,
      color: message.isRead ? const Color(0xFF9BE7FF) : color,
      semanticLabel: label,
    );
  }
}

class _BubbleImage extends StatelessWidget {
  const _BubbleImage({
    required this.link,
    required this.foreground,
    required this.onOpen,
  });

  static const _size = Size(240, 220);

  final Future<String?> link;
  final Color foreground;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    // A fixed box: the list must not jump when a picture arrives.
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox.fromSize(
        size: _size,
        child: FutureBuilder<String?>(
          future: link,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return _placeholder(context, loading: true);
            }
            final url = snapshot.data;
            if (url == null) return _placeholder(context, loading: false);
            return GestureDetector(
              onTap: () => onOpen(url),
              child: Image(
                image: sizedNetworkImage(context, url, _size.width * 1.4),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                semanticLabel: tr(context, uz: 'Rasm', en: 'Photo'),
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : _placeholder(context, loading: true),
                errorBuilder: (context, _, _) =>
                    _placeholder(context, loading: false),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _placeholder(BuildContext context, {required bool loading}) {
    return ColoredBox(
      color: foreground.withValues(alpha: 0.10),
      child: Center(
        child: loading
            ? SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: foreground,
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.broken_image_outlined, color: foreground),
                  const SizedBox(height: 8),
                  Text(
                    tr(context, uz: 'Rasm ochilmadi', en: 'Photo didn’t load'),
                    style: TogetherTypography.bodySmall.copyWith(
                      color: foreground,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The row to write in. It floats over the messages, above whatever else
/// covers the end of the page.
class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.isUploading,
    required this.onChanged,
    required this.onSend,
    required this.onImage,
    this.recording,
    this.onRecord,
    this.onDiscardVoice,
    this.onSendVoice,
  });

  final TextEditingController controller;
  final bool isUploading;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;
  final VoidCallback onImage;

  /// Null when voice messages are switched off or the server has none.
  final VoiceRecording? recording;
  final VoidCallback? onRecord;
  final VoidCallback? onDiscardVoice;
  final VoidCallback? onSendVoice;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        0,
        12,
        4 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Material(
        color: scheme.surfaceContainerLowest,
        elevation: 3,
        shadowColor: Colors.black38,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: recording == null
              ? _typing(context, scheme)
              : ListenableBuilder(
                  listenable: recording!,
                  builder: (context, _) => recording!.state == VoiceState.idle
                      ? _typing(context, scheme)
                      : VoiceBar(
                          recording: recording!,
                          onDiscard: onDiscardVoice!,
                          onSend: onSendVoice!,
                        ),
                ),
        ),
      ),
    );
  }

  Widget _typing(BuildContext context, ColorScheme scheme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        IconButton(
          onPressed: isUploading ? null : onImage,
          icon: isUploading
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.image_outlined),
          tooltip: tr(context, uz: 'Rasm yuborish', en: 'Send a photo'),
        ),
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            minLines: 1,
            maxLines: 5,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: TogetherTypography.bodyLarge.copyWith(
              color: scheme.onSurface,
            ),
            decoration: InputDecoration(
              hintText: tr(context, uz: 'Xabar yozing', en: 'Message'),
              isDense: true,
              filled: false,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 13,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
        const SizedBox(width: 4),
        ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, value, _) {
            final empty = value.text.trim().isEmpty;
            if (empty && recording != null) {
              return IconButton.filled(
                onPressed: onRecord,
                icon: const Icon(Icons.mic_none_rounded, size: 22),
                tooltip: tr(
                  context,
                  uz: 'Ovozli xabar yozish',
                  en: 'Record a voice message',
                ),
              );
            }
            return IconButton.filled(
              onPressed: empty ? null : onSend,
              icon: const Icon(Icons.send_rounded, size: 20),
              tooltip: tr(context, uz: 'Yuborish', en: 'Send'),
            );
          },
        ),
      ],
    );
  }
}

class ChatImageViewer extends StatelessWidget {
  const ChatImageViewer({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: PhotoAppBar(
        title: tr(context, uz: 'Rasm', en: 'Photo'),
      ),
      body: PhotoBody(
        child: InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Image.network(
              url,
              fit: BoxFit.contain,
              cacheWidth: 1600,
              errorBuilder: (context, _, _) => Text(
                tr(context, uz: 'Rasm ochilmadi', en: 'Photo didn’t load'),
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
