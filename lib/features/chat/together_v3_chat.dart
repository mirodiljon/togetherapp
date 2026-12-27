import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/phone.dart';
import '../../core/widgets/empty_state_widget.dart';
import 'chat_controller.dart';
import 'chat_widgets.dart';
import 'supabase_chat_api.dart';
import 'voice/voice_player.dart';
import 'voice/voice_recording.dart';

class TogetherV3Chat extends StatefulWidget {
  const TogetherV3Chat({
    super.key,
    required this.isActive,
    required this.onBack,
    required this.coupleId,
    required this.partnerId,
    required this.partnerName,
    required this.partnerAvatarUrl,
    required this.partnerOnline,
    required this.partnerOpenAt,
    required this.currentUserId,
    this.voiceEnabled = false,
    this.onCall,
    this.api,
    this.recorder,
    this.output,
  });

  final bool isActive;
  final VoidCallback onBack;
  final String coupleId;
  final String partnerId;
  final String partnerName;
  final String partnerAvatarUrl;
  final bool partnerOnline;

  /// See [PresenceController.partnerOpenAt].
  final ValueListenable<DateTime?> partnerOpenAt;
  final String currentUserId;

  /// Whether voice messages can be made here. Received ones always play.
  final bool voiceEnabled;

  /// Starts an audio call. Null when the call part is switched off.
  final VoidCallback? onCall;

  /// Tests pass their own.
  final ChatApi? api;
  final VoiceRecorder? recorder;
  final VoiceOutput? output;

  @override
  State<TogetherV3Chat> createState() => _TogetherV3ChatState();
}

class _TogetherV3ChatState extends State<TogetherV3Chat>
    with WidgetsBindingObserver {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  late final ChatController _chat;
  late final _voice = VoiceRecording(
    widget.recorder ?? PhoneVoiceRecorder(),
    keepAwake: Phone.keepAwake,
  );
  late final _player = VoicePlayer(
    widget.output ?? PhoneVoiceOutput(),
    keepAwake: Phone.keepAwake,
  );
  bool _inForeground = true;

  /// Out of sight, not only behind a question from Android.
  bool _hidden = false;

  /// Far from the newest message: offer a way back down.
  bool _scrolledUp = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _chat =
        ChatController(
            widget.api ??
                SupabaseChatApi(
                  Supabase.instance.client,
                  coupleId: widget.coupleId,
                  userId: widget.currentUserId,
                ),
            userId: widget.currentUserId,
          )
          ..setPartnerOpenAt(widget.partnerOpenAt.value)
          ..setVisible(widget.isActive)
          ..start();
    _scroll.addListener(_onScroll);
    widget.partnerOpenAt.addListener(_onPartnerOpen);
  }

  @override
  void didUpdateWidget(covariant TogetherV3Chat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.partnerOpenAt != widget.partnerOpenAt) {
      oldWidget.partnerOpenAt.removeListener(_onPartnerOpen);
      widget.partnerOpenAt.addListener(_onPartnerOpen);
    }
    if (oldWidget.isActive != widget.isActive) {
      _updateVisible();
      if (!widget.isActive) _quiet();
    }
    if (oldWidget.voiceEnabled && !widget.voiceEnabled) {
      unawaited(_voice.cancel());
    }
  }

  void _onPartnerOpen() => _chat.setPartnerOpenAt(widget.partnerOpenAt.value);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final inForeground = state == AppLifecycleState.resumed;
    if (inForeground && !_inForeground) unawaited(_chat.reload());
    _inForeground = inForeground;
    _updateVisible();
    _hidden = switch (state) {
      AppLifecycleState.resumed => false,
      AppLifecycleState.inactive => _hidden,
      _ => true,
    };
    if (_hidden) _quiet();
  }

  /// Nothing is recorded or played while nobody looks at the chat.
  void _quiet() {
    unawaited(_voice.hold());
    unawaited(_player.pause());
  }

  void _updateVisible() => _chat.setVisible(widget.isActive && _inForeground);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.partnerOpenAt.removeListener(_onPartnerOpen);
    _scroll.dispose();
    _text.dispose();
    _voice.dispose();
    _player.dispose();
    _chat.dispose();
    super.dispose();
  }

  void _onScroll() {
    final position = _scroll.position;
    if (position.extentAfter < 600) unawaited(_chat.loadOlder());
    final scrolledUp = position.pixels > 500;
    if (scrolledUp != _scrolledUp) setState(() => _scrolledUp = scrolledUp);
  }

  void _toNewest() {
    if (!_scroll.hasClients) return;
    unawaited(
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      ),
    );
  }

  void _say(String text, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), action: action, persist: false),
      );
  }

  void _send() {
    final text = _text.text;
    if (text.trim().isEmpty) return;
    if (ChatController.isTooLong(text.trim())) {
      _say(
        tr(
          context,
          uz: 'Xabar juda uzun. Uni bo‘lib yuboring.',
          en: 'The message is too long. Send it in parts.',
        ),
      );
      return;
    }
    _text.clear();
    if (_chat.importantOnly) unawaited(_chat.setImportantOnly(false));
    unawaited(_chat.sendText(text));
    _toNewest();
  }

  Future<void> _record() async {
    try {
      await _player.stop();
      final allowed = await _voice.start();
      if (!mounted) return;
      if (_hidden || !widget.isActive) {
        await _voice.hold();
        return;
      }
      if (allowed) return;
      _say(
        tr(
          context,
          uz: 'Mikrofonga ruxsat berilmagan. Uni telefon sozlamalarida yoqing.',
          en: 'The microphone is not allowed. Turn it on in the phone’s settings.',
        ),
        action: SnackBarAction(
          label: tr(context, uz: 'Sozlamalar', en: 'Settings'),
          onPressed: () => unawaited(Geolocator.openAppSettings()),
        ),
      );
    } catch (error) {
      if (kDebugMode) debugPrint('Voice recording: $error');
      if (!mounted) return;
      _say(
        tr(
          context,
          uz: 'Ovoz yozilmadi. Mikrofon band bo‘lishi mumkin.',
          en: 'Recording didn’t start. The microphone may be in use.',
        ),
      );
    }
  }

  Future<void> _sendVoice() async {
    final note = await _voice.finish();
    if (!mounted) return;
    if (note == null) {
      _say(
        tr(
          context,
          uz: 'Yozuv juda qisqa bo‘ldi. Kamida bir soniya gapiring.',
          en: 'That was too short. Speak for at least a second.',
        ),
      );
      return;
    }
    if (_chat.importantOnly) unawaited(_chat.setImportantOnly(false));
    unawaited(_chat.sendVoice(note));
    _toNewest();
  }

  Future<void> _play(ChatMessage message) async {
    try {
      await _voice.hold();
      await _player.toggle(message.id, () => _chat.soundOf(message));
    } catch (error) {
      if (mounted) _say(friendlyError(context, error));
    }
  }

  Future<void> _pickImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
      if (picked == null || !mounted) return;
      await _chat.sendImage(await picked.readAsBytes(), picked.name);
      _toNewest();
    } catch (error) {
      if (mounted) _say(friendlyError(context, error));
    }
  }

  Future<void> _showActions(ChatMessage message) async {
    final failed = message.state == MessageState.failed;
    if (message.state == MessageState.sending) return;
    final mine = _chat.isMine(message);
    final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      showDragHandle: true,
      builder: (sheet) {
        Widget tile(IconData icon, String title, VoidCallback run) => ListTile(
          leading: Icon(icon),
          title: Text(title),
          onTap: () => Navigator.pop(sheet, run),
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (failed)
                tile(
                  Icons.refresh_rounded,
                  tr(sheet, uz: 'Qayta yuborish', en: 'Send again'),
                  () => _chat.retry(message.id),
                ),
              if (!failed)
                tile(
                  message.isImportant
                      ? Icons.star_border_rounded
                      : Icons.star_rounded,
                  message.isImportant
                      ? tr(
                          sheet,
                          uz: 'Muhimlardan olish',
                          en: 'Remove from important',
                        )
                      : tr(
                          sheet,
                          uz: 'Muhim deb belgilash',
                          en: 'Mark important',
                        ),
                  () => _setImportant(message),
                ),
              if (message.text.isNotEmpty)
                tile(
                  Icons.copy_rounded,
                  tr(sheet, uz: 'Nusxa olish', en: 'Copy'),
                  () => _copy(message),
                ),
              if (failed)
                tile(
                  Icons.delete_outline_rounded,
                  tr(sheet, uz: 'Olib tashlash', en: 'Remove'),
                  () => _chat.discard(message.id),
                )
              else if (_chat.canDelete(message))
                tile(
                  Icons.delete_outline_rounded,
                  tr(
                    sheet,
                    uz: 'Ikkalangizda ham o‘chirish',
                    en: 'Delete for both',
                  ),
                  () => _delete(message),
                )
              else if (mine)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Text(
                    tr(
                      sheet,
                      uz: 'Xabarni yuborilgandan keyin 5 daqiqa ichida o‘chirish mumkin.',
                      en: 'A message can be deleted within 5 minutes of sending.',
                    ),
                    style: Theme.of(sheet).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (mounted) action?.call();
  }

  Future<void> _copy(ChatMessage message) async {
    await Clipboard.setData(ClipboardData(text: message.text));
    if (mounted) _say(tr(context, uz: 'Nusxa olindi', en: 'Copied'));
  }

  Future<void> _setImportant(ChatMessage message) async {
    try {
      await _chat.setImportant(message, !message.isImportant);
    } catch (error) {
      if (mounted) _say(friendlyError(context, error));
    }
  }

  Future<void> _delete(ChatMessage message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          tr(dialog, uz: 'Xabar o‘chirilsinmi?', en: 'Delete the message?'),
        ),
        content: Text(
          tr(
            dialog,
            uz: 'U ikkalangizning suhbatingizdan ham yo‘qoladi.',
            en: 'It will disappear from the chat for both of you.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(tr(dialog, uz: 'Bekor qilish', en: 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(tr(dialog, uz: 'O‘chirish', en: 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await _chat.delete(message);
    } catch (error) {
      if (mounted) _say(friendlyError(context, error));
    }
  }

  void _openImage(String url) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ChatImageViewer(url: url)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _chat,
      builder: (context, _) => Scaffold(
        // The messages go on under the writing row and the bar below it.
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              ChatHeader(
                partnerName: widget.partnerName,
                partnerAvatarUrl: widget.partnerAvatarUrl,
                partnerOnline: widget.partnerOnline,
                partnerTyping: _chat.partnerTyping,
                importantOnly: _chat.importantOnly,
                onBack: widget.onBack,
                onToggleImportant: () =>
                    unawaited(_chat.setImportantOnly(!_chat.importantOnly)),
                onCall: widget.onCall,
              ),
              Expanded(child: Builder(builder: _messages)),
            ],
          ),
        ),
        bottomNavigationBar: ChatComposer(
          controller: _text,
          isUploading: _chat.isUploading,
          onChanged: _chat.textChanged,
          onSend: _send,
          onImage: () => unawaited(_pickImage()),
          recording: widget.voiceEnabled ? _voice : null,
          onRecord: () => unawaited(_record()),
          onDiscardVoice: () => unawaited(_voice.cancel()),
          onSendVoice: () => unawaited(_sendVoice()),
        ),
      ),
    );
  }

  Widget _messages(BuildContext context) {
    final messages = _chat.messages;
    final below = MediaQuery.paddingOf(context).bottom;
    if (messages.isEmpty) {
      if (_chat.isFirstLoad) {
        return const Center(child: CircularProgressIndicator());
      }
      final error = _chat.error;
      if (error != null) {
        return _scrollable(
          EmptyStateWidget(
            icon: const Icon(Icons.cloud_off_rounded, size: 40),
            title: tr(
              context,
              uz: 'Xabarlar yuklanmadi',
              en: 'Messages didn’t load',
            ),
            subtitle: friendlyError(context, error),
            actionLabel: tr(context, uz: 'Qayta urinish', en: 'Try again'),
            onAction: () => unawaited(_chat.reload()),
          ),
        );
      }
      return _scrollable(
        _chat.importantOnly
            ? EmptyStateWidget(
                icon: const Icon(Icons.star_border_rounded, size: 40),
                title: tr(
                  context,
                  uz: 'Muhim xabarlar yo‘q',
                  en: 'No important messages',
                ),
                subtitle: tr(
                  context,
                  uz: 'Xabarni bosib turing va muhim deb belgilang.',
                  en: 'Hold a message and mark it important.',
                ),
              )
            : EmptyStateWidget(
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 40),
                title: tr(
                  context,
                  uz: 'Suhbatni boshlang',
                  en: 'Start the chat',
                ),
                subtitle: tr(
                  context,
                  uz: 'Xabarlaringizni faqat ikkalangiz ko‘rasiz.',
                  en: 'Only the two of you see your messages.',
                ),
              ),
      );
    }
    final olderSpinner = _chat.isLoading && _chat.hasMore;
    return Stack(
      children: [
        ListView.builder(
          controller: _scroll,
          reverse: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(12, 8, 12, 12 + below),
          itemCount: messages.length + (olderSpinner ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == messages.length) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            final message = messages[index];
            final older = index + 1 < messages.length
                ? messages[index + 1]
                : null;
            final newDay =
                older == null ||
                !DateUtils.isSameDay(older.createdAt, message.createdAt);
            final sameSender = older?.senderId == message.senderId;
            return Padding(
              key: ValueKey(message.id),
              padding: EdgeInsets.only(top: newDay || sameSender ? 3 : 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (newDay) DayDivider(day: message.createdAt),
                  ChatBubble(
                    message: message,
                    isMine: _chat.isMine(message),
                    isDelivered: _chat.isDelivered(message),
                    isBusy: _chat.isDeleting(message.id),
                    linkFor: _chat.linkFor,
                    onActions: () => unawaited(_showActions(message)),
                    onOpenImage: _openImage,
                    player: _player,
                    onPlay: () => unawaited(_play(message)),
                  ),
                  if (message.id == _chat.lastReadMineId)
                    _SeenLine(at: message.readAt),
                ],
              ),
            );
          },
        ),
        if (_scrolledUp)
          Positioned(
            right: 12,
            bottom: 12 + below,
            child: FloatingActionButton.small(
              heroTag: null,
              onPressed: _toNewest,
              tooltip: tr(context, uz: 'Oxirgi xabar', en: 'Newest message'),
              child: const Icon(Icons.keyboard_arrow_down_rounded),
            ),
          ),
      ],
    );
  }

  Widget _scrollable(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final below = MediaQuery.paddingOf(context).bottom;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + below),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(0, constraints.maxHeight - 48 - below),
            ),
            child: Center(child: child),
          ),
        );
      },
    );
  }
}

/// A quiet "Seen 14:05" line shown once, under my newest message the partner
/// has read. It replaces the small tick as the clear sign a message landed.
class _SeenLine extends StatelessWidget {
  const _SeenLine({required this.at});

  final DateTime? at;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = at == null ? '' : ' ${DateFormat.Hm().format(at!)}';
    return Padding(
      padding: const EdgeInsets.only(top: 2, right: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Icon(
            Icons.done_all_rounded,
            size: 13,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 4),
          Text(
            tr(context, uz: 'O‘qildi$time', en: 'Seen$time'),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
