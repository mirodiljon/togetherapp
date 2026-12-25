import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_typography.dart';
import '../../core/theme/together_motion.dart';
import '../../core/widgets/gradient_background.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_text_field.dart';
import '../../core/widgets/glass_loading.dart';
import '../../core/widgets/empty_state_widget.dart';

/// Private realtime chat for the pair.
///
/// Database contract (see supabase/migrations):
/// * `messages.media_type` is 'text', 'image' or 'video'.
/// * `messages.media_url` holds a storage PATH in the private
///   `chat-attachments` bucket, never a public URL. A short-lived signed URL
///   is created only when the image is shown.
/// * Attachment paths must be `<couple_id>/<user_id>_<digits>.<ext>`.
/// * Read receipts use `mark_messages_as_read(p_couple_id)`.
/// * Important flag uses `set_message_important(p_message_id, p_is_important)`.
class TogetherV3Chat extends StatefulWidget {
  const TogetherV3Chat({
    super.key,
    required this.onBack,
    required this.coupleId,
    required this.partnerId,
    required this.partnerName,
    required this.partnerAvatarUrl,
    required this.partnerOnline,
    required this.currentUserId,
    this.isActive = true,
    this.initialMessages = const [],
  });

  final VoidCallback onBack;
  final String coupleId;
  final String partnerId;
  final String partnerName;
  final String partnerAvatarUrl;
  final bool partnerOnline;
  final String currentUserId;

  /// True while the chat tab is on screen. Messages are marked as read, and
  /// presence is sent, only while the chat is really visible.
  final bool isActive;
  final List<Map<String, dynamic>> initialMessages;

  @override
  State<TogetherV3Chat> createState() => _TogetherV3ChatState();
}

class _TogetherV3ChatState extends State<TogetherV3Chat>
    with WidgetsBindingObserver {
  static const _attachmentsBucket = 'chat-attachments';
  static const _maxMessageLength = 20000;
  static const _deleteWindow = Duration(minutes: 5);
  static const _onlineWindow = Duration(seconds: 75);
  static const _messageLoadLimit = 300;

  final supabase = Supabase.instance.client;
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _picker = ImagePicker();

  final List<Map<String, dynamic>> _messages = [];
  final Map<String, _SignedUrl> _signedUrls = {};
  final Set<String> _deletingMessageIds = {};

  bool _loading = true;
  String? _loadError;
  bool _sending = false;
  bool _uploading = false;
  bool _partnerTyping = false;
  bool _partnerOnline = false;
  bool _showImportantOnly = false;
  bool _appResumed = true;
  bool _presenceActive = false;

  RealtimeChannel? _chatChannel;
  RealtimeChannel? _presenceChannel;
  Timer? _presenceTimer;
  Timer? _stopTypingTimer;
  Timer? _partnerTypingTimer;
  DateTime? _lastTypingSentAt;

  bool get _hasCouple =>
      widget.coupleId.isNotEmpty && widget.currentUserId.isNotEmpty;
  bool get _visible => widget.isActive && _appResumed;
  bool get _reducedMotion => TogetherMotion.shouldReduceMotion(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _partnerOnline = widget.partnerOnline;
    _messages.addAll(
      widget.initialMessages.map((m) => Map<String, dynamic>.from(m)),
    );

    if (!_hasCouple) {
      _loading = false;
      return;
    }

    _subscribe();
    unawaited(_loadMessages());
    if (_visible) _startPresence();
  }

  @override
  void didUpdateWidget(covariant TogetherV3Chat oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasCouple || widget.isActive == oldWidget.isActive) return;
    _onVisibilityChanged();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (resumed == _appResumed) return;
    _appResumed = resumed;
    if (_hasCouple) _onVisibilityChanged();
  }

  void _onVisibilityChanged() {
    if (_visible) {
      _startPresence();
      unawaited(_markRead());
      _scrollToBottom();
    } else {
      _stopPresence();
      _sendTyping(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopTypingTimer?.cancel();
    _partnerTypingTimer?.cancel();
    _stopPresence();
    final chat = _chatChannel;
    _chatChannel = null;
    if (chat != null) unawaited(supabase.removeChannel(chat));
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Loading and realtime
  // ---------------------------------------------------------------------------

  void _subscribe() {
    _chatChannel = supabase
        .channel('v3_chat_${widget.coupleId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_id',
            value: widget.coupleId,
          ),
          callback: (payload) => _handleMessageChange(payload),
        )
        .onBroadcast(
          event: 'typing',
          callback: (payload) =>
              _handleTypingBroadcast(Map<String, dynamic>.from(payload)),
        )
        .subscribe();
  }

  Future<void> _loadMessages() async {
    try {
      // Newest messages first, then reversed: keeps memory use small on
      // long chats while still showing the latest conversation.
      final rows = await supabase
          .from('messages')
          .select()
          .eq('couple_id', widget.coupleId)
          .order('created_at', ascending: false)
          .limit(_messageLoadLimit);
      if (!mounted) return;

      final byId = <String, Map<String, dynamic>>{};
      for (final row in rows.reversed) {
        final id = row['id']?.toString();
        if (id != null) byId[id] = Map<String, dynamic>.from(row);
      }
      // Keep anything realtime or the user added while we were loading.
      for (final message in _messages) {
        final id = message['id']?.toString();
        if (id != null) byId[id] = message;
      }

      setState(() {
        _messages
          ..clear()
          ..addAll(byId.values)
          ..sort(_compareByCreatedAt);
        _loading = false;
        _loadError = null;
      });
      _scrollToBottom(animate: false);
      unawaited(_markRead());
    } catch (error) {
      debugPrint('Loading chat messages failed: $error');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = error.toString();
      });
    }
  }

  void _handleMessageChange(PostgresChangePayload payload) {
    if (!mounted) return;
    final event = payload.eventType;

    if (event == PostgresChangeEvent.insert) {
      final record = Map<String, dynamic>.from(payload.newRecord);
      final id = record['id']?.toString();
      if (id == null) return;
      final fromPartner =
          record['sender_id']?.toString() != widget.currentUserId;
      setState(() {
        final index = _messages.indexWhere((m) => m['id']?.toString() == id);
        if (index == -1) {
          _messages
            ..add(record)
            ..sort(_compareByCreatedAt);
        } else {
          _messages[index] = record;
        }
        if (fromPartner) _partnerTyping = false;
      });
      _scrollToBottom();
      if (fromPartner) unawaited(_markRead());
    } else if (event == PostgresChangeEvent.update) {
      final record = Map<String, dynamic>.from(payload.newRecord);
      final id = record['id']?.toString();
      if (id == null) return;
      final index = _messages.indexWhere((m) => m['id']?.toString() == id);
      if (index == -1) return;
      setState(() => _messages[index] = record);
    } else if (event == PostgresChangeEvent.delete) {
      final id = payload.oldRecord['id']?.toString();
      if (id == null) return;
      setState(() => _messages.removeWhere((m) => m['id']?.toString() == id));
    }
  }

  static int _compareByCreatedAt(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
  ) {
    final aTime = DateTime.tryParse(a['created_at']?.toString() ?? '');
    final bTime = DateTime.tryParse(b['created_at']?.toString() ?? '');
    if (aTime == null && bTime == null) return 0;
    if (aTime == null) return 1;
    if (bTime == null) return -1;
    return aTime.compareTo(bTime);
  }

  Future<void> _markRead() async {
    if (!_hasCouple || !_visible) return;
    final hasUnread = _messages.any(
      (m) =>
          m['sender_id']?.toString() != widget.currentUserId &&
          m['is_read'] != true,
    );
    if (!hasUnread) return;
    try {
      await supabase.rpc(
        'mark_messages_as_read',
        params: {'p_couple_id': widget.coupleId},
      );
    } catch (error) {
      debugPrint('Marking messages as read failed: $error');
    }
  }

  // ---------------------------------------------------------------------------
  // Presence (partner online status)
  // ---------------------------------------------------------------------------

  void _startPresence() {
    if (_presenceActive || !_hasCouple) return;
    _presenceActive = true;
    _presenceChannel = supabase
        .channel('v3_presence_${widget.coupleId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'couple_presence',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'couple_id',
            value: widget.coupleId,
          ),
          callback: (_) => unawaited(_refreshPartnerPresence()),
        )
        .subscribe();

    unawaited(_sendPresenceHeartbeat());
    unawaited(_refreshPartnerPresence());
    _presenceTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      unawaited(_sendPresenceHeartbeat());
      unawaited(_refreshPartnerPresence());
    });
  }

  void _stopPresence() {
    if (!_presenceActive) return;
    _presenceActive = false;
    _presenceTimer?.cancel();
    _presenceTimer = null;
    final channel = _presenceChannel;
    _presenceChannel = null;
    if (channel != null) unawaited(supabase.removeChannel(channel));
    unawaited(_clearMyPresence());
  }

  Future<void> _sendPresenceHeartbeat() async {
    try {
      await supabase.rpc('update_my_presence');
    } catch (error) {
      debugPrint('Presence heartbeat failed: $error');
    }
  }

  Future<void> _clearMyPresence() async {
    try {
      await supabase.rpc('clear_my_presence');
    } catch (error) {
      debugPrint('Clearing presence failed: $error');
    }
  }

  Future<void> _refreshPartnerPresence() async {
    if (widget.partnerId.isEmpty) return;
    try {
      final row = await supabase
          .from('couple_presence')
          .select('last_seen_at')
          .eq('couple_id', widget.coupleId)
          .eq('user_id', widget.partnerId)
          .maybeSingle();
      final lastSeen = DateTime.tryParse(
        row?['last_seen_at']?.toString() ?? '',
      );
      final age = lastSeen == null ? null : DateTime.now().difference(lastSeen);
      final online = age != null && !age.isNegative && age <= _onlineWindow;
      if (mounted && online != _partnerOnline) {
        setState(() => _partnerOnline = online);
      }
    } catch (error) {
      debugPrint('Loading partner presence failed: $error');
    }
  }

  // ---------------------------------------------------------------------------
  // Typing indicator
  // ---------------------------------------------------------------------------

  void _handleTypingBroadcast(Map<String, dynamic> payload) {
    if (payload['sender_id']?.toString() == widget.currentUserId) return;
    final typing = payload['is_typing'] == true;
    if (!mounted) return;
    setState(() => _partnerTyping = typing);
    _partnerTypingTimer?.cancel();
    if (typing) {
      // Safety net in case the "stopped typing" signal never arrives.
      _partnerTypingTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _partnerTyping = false);
      });
    }
  }

  void _onTextChanged(String value) {
    if (!_hasCouple) return;
    if (value.trim().isEmpty) {
      _sendTyping(false);
      return;
    }
    // Send "typing" at most every 2 seconds instead of on every key press.
    final now = DateTime.now();
    final last = _lastTypingSentAt;
    if (last == null || now.difference(last) > const Duration(seconds: 2)) {
      _lastTypingSentAt = now;
      _sendTyping(true);
    }
    _stopTypingTimer?.cancel();
    _stopTypingTimer = Timer(
      const Duration(seconds: 3),
      () => _sendTyping(false),
    );
  }

  void _sendTyping(bool typing) {
    if (!typing) {
      _stopTypingTimer?.cancel();
      if (_lastTypingSentAt == null) return; // Nothing to cancel.
      _lastTypingSentAt = null;
    }
    final channel = _chatChannel;
    if (channel == null) return;
    unawaited(_broadcastTyping(channel, typing));
  }

  Future<void> _broadcastTyping(RealtimeChannel channel, bool typing) async {
    try {
      await channel.sendBroadcastMessage(
        event: 'typing',
        payload: {'sender_id': widget.currentUserId, 'is_typing': typing},
      );
    } catch (error) {
      debugPrint('Typing signal failed: $error');
    }
  }

  // ---------------------------------------------------------------------------
  // Sending
  // ---------------------------------------------------------------------------

  Future<void> _sendMessage() async {
    if (!_hasCouple || _sending) return;
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    if (text.length > _maxMessageLength) {
      _showMessage(
        tr(
          context,
          uz: 'Xabar juda uzun (ko‘pi bilan $_maxMessageLength belgi).',
          en: 'Message is too long (max $_maxMessageLength characters).',
        ),
      );
      return;
    }

    _textController.clear();
    _sendTyping(false);
    final tempId = 'temp_${DateTime.now().microsecondsSinceEpoch}';
    setState(() {
      _messages.add({
        'id': tempId,
        'couple_id': widget.coupleId,
        'sender_id': widget.currentUserId,
        'content': text,
        'media_type': 'text',
        'media_url': null,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'is_read': false,
        'is_important': false,
      });
      _sending = true;
    });
    _scrollToBottom();

    try {
      final saved = await supabase
          .from('messages')
          .insert({
            'couple_id': widget.coupleId,
            'sender_id': widget.currentUserId,
            'content': text,
            'media_type': 'text',
          })
          .select()
          .single();
      if (!mounted) return;
      _replaceTempMessage(tempId, Map<String, dynamic>.from(saved));
    } catch (error) {
      if (!mounted) return;
      setState(() => _messages.removeWhere((m) => m['id'] == tempId));
      // Give the text back so the user does not lose what they wrote.
      if (_textController.text.isEmpty) _textController.text = text;
      _showMessage(
        tr(
          context,
          uz: 'Xabar yuborilmadi. Internetni tekshirib, qayta urinib ko‘ring.',
          en: 'Message was not sent. Check your connection and try again.',
        ),
      );
      debugPrint('Sending message failed: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _replaceTempMessage(String tempId, Map<String, dynamic> saved) {
    final savedId = saved['id']?.toString();
    setState(() {
      _messages.removeWhere((m) => m['id'] == tempId);
      // Realtime may already have delivered the saved row.
      final alreadyThere =
          savedId != null &&
          _messages.any((m) => m['id']?.toString() == savedId);
      if (!alreadyThere) {
        _messages
          ..add(saved)
          ..sort(_compareByCreatedAt);
      }
    });
  }

  Future<void> _pickAndSendImage() async {
    if (!_hasCouple || _uploading) return;

    XFile? file;
    try {
      file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
    } catch (error) {
      debugPrint('Opening gallery failed: $error');
      if (mounted) {
        _showMessage(
          tr(
            context,
            uz: 'Galereyani ochib bo‘lmadi.',
            en: 'Could not open the gallery.',
          ),
        );
      }
      return;
    }
    if (file == null || !mounted) return;

    final ext = _imageExtension(file.name);
    // Must match the storage and messages RLS policies exactly.
    final path =
        '${widget.coupleId}/${widget.currentUserId}_'
        '${DateTime.now().millisecondsSinceEpoch}.$ext';

    setState(() => _uploading = true);
    var uploaded = false;
    try {
      final bytes = await file.readAsBytes();
      await supabase.storage
          .from(_attachmentsBucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: _imageMimeType(ext),
              upsert: false,
            ),
          );
      uploaded = true;

      final saved = await supabase
          .from('messages')
          .insert({
            'couple_id': widget.coupleId,
            'sender_id': widget.currentUserId,
            'media_type': 'image',
            'media_url': path,
          })
          .select()
          .single();
      if (!mounted) return;
      final savedMessage = Map<String, dynamic>.from(saved);
      final savedId = savedMessage['id']?.toString();
      setState(() {
        final alreadyThere =
            savedId != null &&
            _messages.any((m) => m['id']?.toString() == savedId);
        if (!alreadyThere) {
          _messages
            ..add(savedMessage)
            ..sort(_compareByCreatedAt);
        }
      });
      _scrollToBottom();
    } catch (error) {
      debugPrint('Sending image failed: $error');
      if (uploaded) {
        // Do not leave an orphan file in storage if the message failed.
        try {
          await supabase.storage.from(_attachmentsBucket).remove([path]);
        } catch (_) {}
      }
      if (mounted) {
        _showMessage(
          tr(
            context,
            uz: 'Rasm yuborilmadi. Qayta urinib ko‘ring.',
            en: 'The image was not sent. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  static String _imageExtension(String fileName) {
    const allowed = {'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'gif'};
    final dot = fileName.lastIndexOf('.');
    final ext = dot == -1 ? '' : fileName.substring(dot + 1).toLowerCase();
    return allowed.contains(ext) ? ext : 'jpg';
  }

  static String _imageMimeType(String ext) {
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'heic':
        return 'image/heic';
      case 'heif':
        return 'image/heif';
      default:
        return 'image/jpeg';
    }
  }

  /// Signed URLs expire after one hour, so they are cached for 55 minutes
  /// and created again after that.
  Future<String?> _signedUrlFor(String path) {
    final now = DateTime.now();
    final cached = _signedUrls[path];
    if (cached != null && cached.expiresAt.isAfter(now)) return cached.url;
    final future = _createSignedUrl(path);
    _signedUrls[path] = _SignedUrl(
      url: future,
      expiresAt: now.add(const Duration(minutes: 55)),
    );
    return future;
  }

  Future<String?> _createSignedUrl(String path) async {
    try {
      return await supabase.storage
          .from(_attachmentsBucket)
          .createSignedUrl(path, 3600);
    } catch (error) {
      debugPrint('Signed URL failed: $error');
      _signedUrls.remove(path); // Try again on the next build.
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Message actions
  // ---------------------------------------------------------------------------

  bool _canDelete(Map<String, dynamic> message) {
    final id = message['id']?.toString() ?? '';
    if (id.isEmpty || id.startsWith('temp_')) return false;
    if (message['sender_id']?.toString() != widget.currentUserId) return false;
    final created = DateTime.tryParse(message['created_at']?.toString() ?? '');
    if (created == null) return false;
    return DateTime.now().difference(created) <= _deleteWindow;
  }

  Future<void> _toggleImportant(Map<String, dynamic> message) async {
    final id = message['id']?.toString() ?? '';
    if (id.isEmpty || id.startsWith('temp_')) return;
    final next = message['is_important'] != true;
    try {
      final changed = await supabase.rpc(
        'set_message_important',
        params: {'p_message_id': id, 'p_is_important': next},
      );
      if (changed != true) throw StateError('Message was not updated.');
      if (!mounted) return;
      final index = _messages.indexWhere((m) => m['id']?.toString() == id);
      if (index != -1) {
        setState(
          () => _messages[index] = {..._messages[index], 'is_important': next},
        );
      }
    } catch (error) {
      debugPrint('Setting important failed: $error');
      if (mounted) {
        _showMessage(
          tr(
            context,
            uz: 'Muhim belgisini saqlab bo‘lmadi.',
            en: 'Could not update the important flag.',
          ),
        );
      }
    }
  }

  Future<void> _deleteMessage(Map<String, dynamic> message) async {
    final id = message['id']?.toString() ?? '';
    if (!_canDelete(message) || _deletingMessageIds.contains(id)) {
      _showMessage(
        tr(
          context,
          uz: 'Faqat o‘zingiz yuborgan xabarni 5 daqiqa ichida o‘chira olasiz.',
          en: 'You can delete only your own messages, within 5 minutes.',
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(context, uz: 'Xabarni o‘chirish', en: 'Delete message')),
        content: Text(
          tr(
            context,
            uz: 'Bu xabar ikkalangiz uchun ham o‘chiriladi.',
            en: 'This message will be deleted for both of you.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr(context, uz: 'Bekor qilish', en: 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr(context, uz: 'O‘chirish', en: 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deletingMessageIds.add(id));
    try {
      // RLS silently skips rows it does not allow, so check the result.
      final deleted = await supabase
          .from('messages')
          .delete()
          .eq('id', id)
          .select('id');
      if (deleted.isEmpty) {
        throw StateError('The database did not delete the message.');
      }
      final mediaPath = message['media_url']?.toString();
      if (mediaPath != null && mediaPath.isNotEmpty) {
        try {
          await supabase.storage.from(_attachmentsBucket).remove([mediaPath]);
        } catch (_) {
          // The message is gone; a leftover file is cleaned up server-side.
        }
      }
      if (!mounted) return;
      setState(() => _messages.removeWhere((m) => m['id']?.toString() == id));
    } catch (error) {
      debugPrint('Deleting message failed: $error');
      if (mounted) {
        _showMessage(
          tr(
            context,
            uz: 'Xabarni o‘chirib bo‘lmadi.',
            en: 'Could not delete the message.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _deletingMessageIds.remove(id));
    }
  }

  void _showActions(Map<String, dynamic> message) {
    final id = message['id']?.toString() ?? '';
    if (id.isEmpty || id.startsWith('temp_')) return;
    final important = message['is_important'] == true;
    final canDelete = _canDelete(message);

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                important ? Icons.push_pin_outlined : Icons.push_pin,
              ),
              title: Text(
                important
                    ? tr(
                        context,
                        uz: 'Muhimlikdan olib tashlash',
                        en: 'Remove from important',
                      )
                    : tr(
                        context,
                        uz: 'Muhim deb belgilash',
                        en: 'Mark as important',
                      ),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                unawaited(_toggleImportant(message));
              },
            ),
            if (canDelete)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(tr(context, uz: 'O‘chirish', en: 'Delete')),
                onTap: () {
                  Navigator.pop(sheetContext);
                  unawaited(_deleteMessage(message));
                },
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // UI helpers
  // ---------------------------------------------------------------------------

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _scrollToBottom({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent;
      if (!animate || _reducedMotion) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: TogetherMotion.medium,
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _dateLabel(String? iso) {
    final dt = DateTime.tryParse(iso ?? '')?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(dt.year, dt.month, dt.day);
    if (day == today) return tr(context, uz: 'Bugun', en: 'Today');
    if (day == today.subtract(const Duration(days: 1))) {
      return tr(context, uz: 'Kecha', en: 'Yesterday');
    }
    return DateFormat('dd.MM.yyyy').format(dt);
  }

  void _openImage(String url) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => _ChatImageViewer(url: url)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GradientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(72),
          child: SafeArea(
            bottom: false,
            child: V3ChatHeader(
              partnerName: widget.partnerName,
              partnerAvatarUrl: widget.partnerAvatarUrl,
              partnerOnline: _hasCouple && _partnerOnline,
              partnerTyping: _partnerTyping,
              showImportantOnly: _showImportantOnly,
              onToggleImportant: _hasCouple
                  ? () =>
                        setState(() => _showImportantOnly = !_showImportantOnly)
                  : null,
              onBack: widget.onBack,
            ),
          ),
        ),
        body: Column(
          children: [
            Expanded(child: _buildMessageArea()),
            if (_hasCouple)
              V3ChatComposer(
                controller: _textController,
                onChanged: _onTextChanged,
                onSend: _sendMessage,
                onAttach: _pickAndSendImage,
                sending: _sending,
                uploading: _uploading,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageArea() {
    if (!_hasCouple) {
      return EmptyStateWidget(
        title: tr(context, uz: 'Avval juftingizni ulang', en: 'Pair first'),
        subtitle: tr(
          context,
          uz: 'Shaxsiy suhbat juftlik ulangandan keyin ochiladi.',
          en: 'The private chat opens after you pair with your partner.',
        ),
      );
    }
    if (_loading) return const Center(child: GlassLoadingIndicator());
    if (_loadError != null && _messages.isEmpty) {
      return EmptyStateWidget(
        title: tr(
          context,
          uz: 'Xabarlarni yuklab bo‘lmadi',
          en: 'Could not load messages',
        ),
        subtitle: tr(
          context,
          uz: 'Internetni tekshirib, qayta urinib ko‘ring.',
          en: 'Check your connection and try again.',
        ),
        actionLabel: tr(context, uz: 'Qayta urinish', en: 'Try again'),
        onAction: () {
          setState(() {
            _loading = true;
            _loadError = null;
          });
          unawaited(_loadMessages());
        },
      );
    }

    final visibleMessages = _showImportantOnly
        ? _messages.where((m) => m['is_important'] == true).toList()
        : _messages;

    if (visibleMessages.isEmpty) {
      return EmptyStateWidget(
        title: _showImportantOnly
            ? tr(
                context,
                uz: 'Muhim xabarlar yo‘q',
                en: 'No important messages',
              )
            : tr(context, uz: 'Hali xabar yo‘q', en: 'No messages yet'),
        subtitle: _showImportantOnly
            ? tr(
                context,
                uz: 'Xabarni bosib turing va “Muhim” deb belgilang.',
                en: 'Long-press a message to mark it as important.',
              )
            : tr(
                context,
                uz: 'Juftingizga birinchi xabarni yozing.',
                en: 'Send the first message to your partner.',
              ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(12),
      itemCount: visibleMessages.length,
      itemBuilder: (context, i) {
        final message = visibleMessages[i];
        final previous = i > 0 ? visibleMessages[i - 1] : null;
        final dateLabel = _dateLabel(message['created_at']?.toString());
        final showDate =
            previous == null ||
            _dateLabel(previous['created_at']?.toString()) != dateLabel;
        final isMine = message['sender_id']?.toString() == widget.currentUserId;
        final mediaType = message['media_type']?.toString() ?? 'text';
        final mediaPath = message['media_url']?.toString() ?? '';
        final imageUrl = mediaType == 'image' && mediaPath.isNotEmpty
            ? _signedUrlFor(mediaPath)
            : null;
        final id = message['id']?.toString() ?? '';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDate)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: Text(dateLabel, style: TogetherTypography.bodySmall),
                ),
              ),
            V3ChatBubble(
              message: message,
              isMine: isMine,
              isPending: id.startsWith('temp_'),
              isDeleting: _deletingMessageIds.contains(id),
              imageUrl: imageUrl,
              onLongPress: () => _showActions(message),
              onImageTap: _openImage,
            ),
          ],
        );
      },
    );
  }
}

class _SignedUrl {
  const _SignedUrl({required this.url, required this.expiresAt});

  final Future<String?> url;
  final DateTime expiresAt;
}

class V3ChatHeader extends StatelessWidget {
  const V3ChatHeader({
    super.key,
    required this.partnerName,
    required this.partnerAvatarUrl,
    required this.partnerOnline,
    required this.onBack,
    this.partnerTyping = false,
    this.showImportantOnly = false,
    this.onToggleImportant,
  });

  final String partnerName;
  final String partnerAvatarUrl;
  final bool partnerOnline;
  final bool partnerTyping;
  final bool showImportantOnly;
  final VoidCallback? onToggleImportant;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final mutedColor = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.6);
    final status = partnerTyping
        ? tr(context, uz: 'yozmoqda...', en: 'typing...')
        : partnerOnline
        ? tr(context, uz: 'onlayn', en: 'online')
        : tr(context, uz: 'oflayn', en: 'offline');

    return GlassCard(
      child: Row(
        children: [
          IconButton(
            tooltip: tr(context, uz: 'Orqaga', en: 'Back'),
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back),
          ),
          CircleAvatar(
            backgroundImage: partnerAvatarUrl.isNotEmpty
                ? NetworkImage(partnerAvatarUrl)
                : null,
            child: partnerAvatarUrl.isEmpty ? const Icon(Icons.person) : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  partnerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TogetherTypography.titleMedium,
                ),
                Text(
                  status,
                  style: TogetherTypography.bodySmall.copyWith(
                    color: partnerOnline || partnerTyping
                        ? TogetherColors.online
                        : mutedColor,
                  ),
                ),
              ],
            ),
          ),
          if (onToggleImportant != null)
            IconButton(
              tooltip: showImportantOnly
                  ? tr(context, uz: 'Barcha xabarlar', en: 'All messages')
                  : tr(context, uz: 'Muhim xabarlar', en: 'Important messages'),
              onPressed: onToggleImportant,
              icon: Icon(
                showImportantOnly ? Icons.push_pin : Icons.push_pin_outlined,
                color: showImportantOnly ? TogetherColors.primary : null,
              ),
            ),
        ],
      ),
    );
  }
}

class V3ChatBubble extends StatelessWidget {
  const V3ChatBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.onLongPress,
    required this.onImageTap,
    this.imageUrl,
    this.isPending = false,
    this.isDeleting = false,
  });

  final Map<String, dynamic> message;
  final bool isMine;
  final bool isPending;
  final bool isDeleting;

  /// Signed URL for an image message, or null for other messages.
  final Future<String?>? imageUrl;
  final VoidCallback onLongPress;
  final ValueChanged<String> onImageTap;

  @override
  Widget build(BuildContext context) {
    final mediaType = message['media_type']?.toString() ?? 'text';
    final content = message['content']?.toString() ?? '';
    final isRead = message['is_read'] == true;
    final isImportant = message['is_important'] == true;
    final mutedColor = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.55);
    final created = DateTime.tryParse(
      message['created_at']?.toString() ?? '',
    )?.toLocal();
    final maxWidth = MediaQuery.sizeOf(context).width * 0.75;

    final Widget body;
    if (mediaType == 'image') {
      body = _ImageContent(imageUrl: imageUrl, onTap: onImageTap);
    } else if (mediaType == 'video') {
      body = SizedBox(
        width: 200,
        height: 120,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.videocam_outlined),
              Text(
                tr(context, uz: 'Video', en: 'Video'),
                style: TogetherTypography.bodySmall,
              ),
            ],
          ),
        ),
      );
    } else {
      body = Text(content, style: TogetherTypography.bodyMedium);
    }

    return Opacity(
      opacity: isDeleting ? 0.5 : 1,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Align(
          alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: GlassCard(
              margin: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: isMine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (isImportant)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Icon(
                        Icons.push_pin,
                        size: 14,
                        color: TogetherColors.primary,
                      ),
                    ),
                  body,
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (created != null)
                        Text(
                          DateFormat('HH:mm').format(created),
                          style: TogetherTypography.bodySmall.copyWith(
                            color: mutedColor,
                            fontSize: 11,
                          ),
                        ),
                      if (isMine) ...[
                        const SizedBox(width: 4),
                        Icon(
                          isPending
                              ? Icons.schedule
                              : isRead
                              ? Icons.done_all
                              : Icons.done,
                          size: 14,
                          color: isRead ? TogetherColors.primary : mutedColor,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ImageContent extends StatelessWidget {
  const _ImageContent({required this.imageUrl, required this.onTap});

  final Future<String?>? imageUrl;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final future = imageUrl;
    if (future == null) return const _ImagePlaceholder(failed: true);
    return FutureBuilder<String?>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _ImagePlaceholder();
        }
        final url = snapshot.data;
        if (url == null) return const _ImagePlaceholder(failed: true);
        return GestureDetector(
          onTap: () => onTap(url),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              url,
              width: 220,
              fit: BoxFit.cover,
              // Decode at display size to save memory on small phones.
              cacheWidth: 660,
              errorBuilder: (context, error, stackTrace) =>
                  const _ImagePlaceholder(failed: true),
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : const _ImagePlaceholder(),
            ),
          ),
        );
      },
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder({this.failed = false});

  final bool failed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      height: 160,
      child: Center(
        child: failed
            ? const Icon(Icons.broken_image_outlined)
            : const GlassLoadingIndicator(),
      ),
    );
  }
}

class _ChatImageViewer extends StatelessWidget {
  const _ChatImageViewer({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 4,
          child: Image.network(
            url,
            errorBuilder: (context, error, stackTrace) =>
                const Icon(Icons.broken_image_outlined, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class V3ChatComposer extends StatelessWidget {
  const V3ChatComposer({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onSend,
    required this.onAttach,
    required this.sending,
    required this.uploading,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final bool sending;
  final bool uploading;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            GlassButton(
              onPressed: uploading ? null : onAttach,
              child: uploading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      Icons.image_outlined,
                      semanticLabel: tr(
                        context,
                        uz: 'Rasm yuborish',
                        en: 'Send image',
                      ),
                    ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GlassTextField(
                controller: controller,
                hint: tr(context, uz: 'Xabar yozing', en: 'Message'),
                textInputAction: TextInputAction.send,
                textCapitalization: TextCapitalization.sentences,
                onChanged: onChanged,
                onSubmitted: (_) => onSend(),
              ),
            ),
            const SizedBox(width: 8),
            GlassButton(
              onPressed: sending ? null : onSend,
              child: sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      Icons.send,
                      semanticLabel: tr(context, uz: 'Yuborish', en: 'Send'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
