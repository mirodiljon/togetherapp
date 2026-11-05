import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pairing_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({this.isActive = true, this.onBack, super.key});

  final bool isActive;
  final VoidCallback? onBack;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  final supabase = Supabase.instance.client;
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();

  static const Color purple = Color(0xFF9B87D4);
  Color get darkText => Theme.of(context).colorScheme.onSurface;
  Color get lightBg => Theme.of(context).scaffoldBackgroundColor;

  bool _loading = true;
  bool _isPaired = false;
  String? _coupleId;
  Map<String, dynamic>? _partnerProfile;

  List<Map<String, dynamic>> _messages = [];
  RealtimeChannel? _chatChannel;
  bool _isPartnerTyping = false;
  bool _sendingMessage = false;
  Timer? _typingTimer;
  Timer? _stopTypingDebounce;
  bool _uploadingMedia = false;
  bool _appResumed = true;
  String? _tableMissingError;
  final Map<String, _CachedSignedUrl> _signedMediaUrls = {};
  final Map<String, _CachedSignedUrl> _partnerAvatarUrls = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initChat();
  }

  @override
  void didUpdateWidget(covariant ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      _markMessagesReadIfVisible();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasResumed = _appResumed;
    _appResumed = state == AppLifecycleState.resumed;
    if (!wasResumed && _appResumed) _markMessagesReadIfVisible();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _textController.dispose();
    _scrollController.dispose();
    _typingTimer?.cancel();
    _stopTypingDebounce?.cancel();
    _chatChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> _initChat() async {
    final user = supabase.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      // 1. Try atomic RPC get_my_pairing_info
      try {
        final pairInfo = await supabase.rpc('get_my_pairing_info');
        if (pairInfo is Map && pairInfo['is_paired'] == true) {
          final coupleId = pairInfo['couple_id']?.toString();
          final pProfile = pairInfo['partner_profile'] is Map
              ? Map<String, dynamic>.from(pairInfo['partner_profile'])
              : null;

          if (coupleId != null && mounted) {
            setState(() {
              _isPaired = true;
              _coupleId = coupleId;
              _partnerProfile = pProfile;
            });
            await _loadMessages();
            _subscribeToRealtime();
            _markMessagesReadIfVisible();
            return;
          }
        }
      } catch (_) {
        // Fallback to table queries below
      }

      // 2. Direct table fallback if user belongs to a couple
      final membership = await supabase
          .from('couple_members')
          .select('couple_id')
          .eq('user_id', user.id)
          .maybeSingle();

      if (membership != null && membership['couple_id'] != null) {
        final coupleId = membership['couple_id'].toString();

        // 2. Fetch partner's profile
        final partnerMembership = await supabase
            .from('couple_members')
            .select('user_id')
            .eq('couple_id', coupleId)
            .neq('user_id', user.id)
            .maybeSingle();

        Map<String, dynamic>? pProfile;
        if (partnerMembership != null) {
          final pId = partnerMembership['user_id'];
          pProfile = await supabase
              .from('profiles')
              .select()
              .eq('id', pId)
              .maybeSingle();
        }

        if (mounted) {
          setState(() {
            _isPaired = true;
            _coupleId = coupleId;
            _partnerProfile = pProfile;
          });
        }

        // 3. Load messages & subscribe to realtime
        await _loadMessages();
        _subscribeToRealtime();
        _markMessagesReadIfVisible();
      } else {
        if (mounted) {
          setState(() {
            _isPaired = false;
            _coupleId = null;
          });
        }
      }
    } catch (e) {
      debugPrint('Error initializing chat: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMessages({bool merge = false}) async {
    if (_coupleId == null) return;
    try {
      final data = await supabase
          .from('messages')
          .select()
          .eq('couple_id', _coupleId!)
          .order('created_at', ascending: true);

      if (mounted) {
        setState(() {
          final loaded = List<Map<String, dynamic>>.from(data);
          if (merge) {
            final messagesById = {
              for (final message in _messages)
                message['id'].toString(): message,
            };
            for (final message in loaded) {
              messagesById[message['id'].toString()] = message;
            }
            _messages = messagesById.values.toList()
              ..sort(
                (a, b) => a['created_at'].toString().compareTo(
                  b['created_at'].toString(),
                ),
              );
          } else {
            _messages = loaded;
          }
          _tableMissingError = null;
        });
        _scrollToBottom();
      }
    } on PostgrestException catch (e) {
      // If table doesn't exist yet, show friendly guidance
      if (e.code == 'PGRST205' ||
          e.code == '42P01' ||
          e.message.contains('relation "public.messages" does not exist')) {
        if (mounted) {
          setState(() {
            _tableMissingError = _messagesMigrationHint;
          });
        }
      } else {
        debugPrint('Error loading messages: ${e.message}');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Xabarlarni yuklab bo‘lmadi: ${e.message}')),
          );
        }
      }
    } catch (e) {
      debugPrint('Error loading messages: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Xabarlarni yuklab bo‘lmadi: $e')),
        );
      }
    }
  }

  void _subscribeToRealtime() {
    if (_coupleId == null) return;
    _chatChannel?.unsubscribe();

    _chatChannel = supabase.channel('chat_room_$_coupleId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'couple_id',
          value: _coupleId!,
        ),
        callback: (payload) {
          _handleMessagePayload(payload);
        },
      )
      ..onBroadcast(
        event: 'typing',
        callback: (payload) {
          final senderId = payload['sender_id'];
          if (senderId != supabase.auth.currentUser?.id) {
            final isTyping = payload['is_typing'] == true;
            if (mounted) {
              setState(() => _isPartnerTyping = isTyping);
              _typingTimer?.cancel();
              if (isTyping) {
                _typingTimer = Timer(const Duration(seconds: 4), () {
                  if (mounted) setState(() => _isPartnerTyping = false);
                });
              }
            }
          }
        },
      )
      ..subscribe((status, error) {
        if (status == RealtimeSubscribeStatus.subscribed) {
          unawaited(
            _loadMessages(merge: true)
                .then((_) => _markMessagesReadIfVisible()),
          );
        } else if (status == RealtimeSubscribeStatus.channelError ||
            status == RealtimeSubscribeStatus.timedOut) {
          debugPrint('Chat realtime connection failed: $error');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Realtime chat ulanmayapti. Xabarlarni qo‘lda yangilang.',
                ),
              ),
            );
          }
        }
      });
  }

  void _markMessagesReadIfVisible() {
    if (widget.isActive && _appResumed) unawaited(_markMessagesRead());
  }

  void _handleMessagePayload(PostgresChangePayload payload) {
    if (!mounted) return;

    if (payload.eventType == PostgresChangeEvent.insert) {
      final newRecord = payload.newRecord;
      setState(() {
        final existingIndex = _messages.indexWhere(
          (m) => m['id'] == newRecord['id'],
        );
        if (existingIndex == -1) {
          _messages.add(newRecord);
        }
      });
      _scrollToBottom();
      _markMessagesReadIfVisible();
    } else if (payload.eventType == PostgresChangeEvent.update) {
      final updatedRecord = payload.newRecord;
      setState(() {
        final index = _messages.indexWhere(
          (m) => m['id'] == updatedRecord['id'],
        );
        if (index != -1) {
          _messages[index] = updatedRecord;
        }
      });
    } else if (payload.eventType == PostgresChangeEvent.delete) {
      final oldRecord = payload.oldRecord;
      setState(() {
        _messages.removeWhere((m) => m['id'] == oldRecord['id']);
      });
    }
  }

  Future<void> _markMessagesRead() async {
    if (!widget.isActive || !_appResumed || _coupleId == null) return;
    if (supabase.auth.currentUser == null) return;

    try {
      await supabase.rpc(
        'mark_messages_as_read',
        params: {'p_couple_id': _coupleId!},
      );
    } catch (e) {
      debugPrint('Error marking chat messages as read: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('O‘qilganlikni saqlab bo‘lmadi: $e')),
        );
      }
    }
  }

  void _onTextChanged(String text) {
    if (_chatChannel == null) return;
    final isTyping = text.trim().isNotEmpty;
    _chatChannel?.sendBroadcastMessage(
      event: 'typing',
      payload: {
        'sender_id': supabase.auth.currentUser?.id,
        'is_typing': isTyping,
      },
    );

    _stopTypingDebounce?.cancel();
    if (isTyping) {
      _stopTypingDebounce = Timer(const Duration(seconds: 3), () {
        _chatChannel?.sendBroadcastMessage(
          event: 'typing',
          payload: {
            'sender_id': supabase.auth.currentUser?.id,
            'is_typing': false,
          },
        );
      });
    }
  }

  Future<void> _sendMessage({
    String? mediaUrl,
    String mediaType = 'text',
  }) async {
    final text = _textController.text.trim();
    if (text.isEmpty && mediaUrl == null) return;
    if (!mounted || _coupleId == null || _sendingMessage) return;

    final user = supabase.auth.currentUser;
    if (user == null) return;

    setState(() => _sendingMessage = true);

    try {
      final savedMessage = await supabase
          .from('messages')
          .insert({
            'couple_id': _coupleId,
            'sender_id': user.id,
            'content': text.isEmpty ? null : text,
            'media_url': mediaUrl,
            'media_type': mediaType,
            'is_read': false,
            'created_at': DateTime.now().toUtc().toIso8601String(),
          })
          .select()
          .single();
      if (mounted) {
        setState(() {
          if (!_messages.any(
            (message) => message['id'] == savedMessage['id'],
          )) {
            _messages.add(Map<String, dynamic>.from(savedMessage));
          }
        });
        _scrollToBottom();
      }
      if (mounted && _textController.text.trim() == text) {
        _textController.clear();
        _onTextChanged('');
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        final missingTable = _isMissingMessagesTable(e);
        if (missingTable) {
          setState(() => _tableMissingError = _messagesMigrationHint);
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_postgrestErrorMessage(e, missingTable))),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Xabar yuborilmadi: $e')));
      }
    } finally {
      if (mounted) setState(() => _sendingMessage = false);
    }
  }

  static const _messagesMigrationHint =
      'Supabase’da xabarlar jadvali yo‘q. Yangi migratsiyani bazaga qo‘llang '
      '(`supabase db push`).';

  bool _isMissingMessagesTable(PostgrestException error) {
    return error.code == 'PGRST205' ||
        error.code == '42P01' ||
        error.message.contains('relation "public.messages" does not exist');
  }

  String _postgrestErrorMessage(PostgrestException error, bool missingTable) {
    if (missingTable) return _messagesMigrationHint;
    if (error.code == '42501' || error.code == '403') {
      return 'Xabar yuborishga ruxsat yo‘q. Juftlik holati va Supabase RLS '
          'migratsiyalarini tekshiring.';
    }
    return 'Xabar yuborilmadi: ${error.message}';
  }

  Future<void> _pickAndSendMedia(
    ImageSource source, {
    bool isVideo = false,
  }) async {
    final user = supabase.auth.currentUser;
    if (user == null || _coupleId == null) return;

    try {
      XFile? file;
      if (isVideo) {
        file = await _picker.pickVideo(source: source);
      } else {
        file = await _picker.pickImage(source: source, imageQuality: 80);
      }

      if (file == null) return;

      setState(() => _uploadingMedia = true);

      final bytes = await file.readAsBytes();
      final ext = file.name.split('.').last.toLowerCase();
      final filename =
          '${user.id}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final path = '$_coupleId/$filename';

      await supabase.storage
          .from('chat-attachments')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: isVideo ? 'video/$ext' : 'image/$ext',
              upsert: false,
            ),
          );

      await _sendMessage(
        mediaUrl: path,
        mediaType: isVideo ? 'video' : 'image',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Media yuklashda xatolik: $e')));
      }
    } finally {
      if (mounted) setState(() => _uploadingMedia = false);
    }
  }

  void _showMediaOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildMediaOptionItem(
                      icon: Icons.photo_library_rounded,
                      label: 'Galereya',
                      color: const Color(0xFF8B78D6),
                      onTap: () {
                        Navigator.pop(context);
                        _pickAndSendMedia(ImageSource.gallery);
                      },
                    ),
                    _buildMediaOptionItem(
                      icon: Icons.camera_alt_rounded,
                      label: 'Kamera',
                      color: const Color(0xFFE99AB8),
                      onTap: () {
                        Navigator.pop(context);
                        _pickAndSendMedia(ImageSource.camera);
                      },
                    ),
                    _buildMediaOptionItem(
                      icon: Icons.videocam_rounded,
                      label: 'Video',
                      color: const Color(0xFFE5B76D),
                      onTap: () {
                        Navigator.pop(context);
                        _pickAndSendMedia(ImageSource.gallery, isVideo: true);
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMediaOptionItem({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: color.withValues(alpha: 0.15),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: darkText,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteMessage(String messageId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Xabarni o‘chirish'),
        content: const Text('Haqiqatan ham bu xabarni o‘chirmoqchimisiz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Bekor qilish'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('O‘chirish'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await supabase.from('messages').delete().eq('id', messageId);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Xabarni o‘chirishda xatolik: $e')),
          );
        }
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: lightBg,
        body: Center(child: CircularProgressIndicator(color: purple)),
      );
    }

    if (!_isPaired) {
      return _buildUnpairedPlaceholder();
    }

    return Scaffold(
      backgroundColor: lightBg,
      appBar: _buildChatAppBar(),
      body: Column(
        children: [
          if (_tableMissingError != null)
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3CD),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFFEEBA)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Color(0xFF856404)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _tableMissingError!,
                      style: const TextStyle(
                        color: Color(0xFF856404),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _messages.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      final isMe =
                          msg['sender_id'] == supabase.auth.currentUser?.id;
                      final showDate =
                          index == 0 ||
                          !_isSameDay(
                            _messages[index - 1]['created_at'],
                            msg['created_at'],
                          );

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (showDate) _buildDateSeparator(msg['created_at']),
                          _buildMessageBubble(msg, isMe),
                        ],
                      );
                    },
                  ),
          ),
          if (_isPartnerTyping) _buildTypingIndicatorBar(),
          if (_uploadingMedia)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              color: Colors.white,
              child: const Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: purple,
                    ),
                  ),
                  SizedBox(width: 12),
                  Text(
                    'Fayl yuklanmoqda...',
                    style: TextStyle(color: Colors.black54, fontSize: 13),
                  ),
                ],
              ),
            ),
          _buildMessageInputField(),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildChatAppBar() {
    final name = _partnerProfile?['display_name'] ?? 'Juftingiz';
    final emoji = _partnerProfile?['emoji_status'] ?? '❤️';
    final avatarPath = _partnerProfile?['avatar_path'];

    return AppBar(
      backgroundColor: Theme.of(context).colorScheme.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios_new_rounded, color: darkText),
        onPressed: widget.onBack ?? () => Navigator.maybePop(context),
      ),
      titleSpacing: 0,
      title: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: const Color(0xFFF0EAFE),
            child: avatarPath == null
                ? Text(emoji, style: const TextStyle(fontSize: 18))
                : FutureBuilder<String>(
                    future: _resolvePartnerAvatarUrl(avatarPath),
                    builder: (context, snapshot) {
                      final url = snapshot.data;
                      if (url == null || snapshot.hasError) {
                        return Text(
                          emoji,
                          style: const TextStyle(fontSize: 18),
                        );
                      }
                      return ClipOval(
                        child: Image.network(
                          url,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              Text(emoji, style: const TextStyle(fontSize: 18)),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  color: darkText,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                _isPartnerTyping ? 'yozmoqda...' : 'birgalikdagi chat',
                style: TextStyle(
                  color: _isPartnerTyping ? purple : Colors.black45,
                  fontSize: 12,
                  fontStyle: _isPartnerTyping
                      ? FontStyle.italic
                      : FontStyle.normal,
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh_rounded, color: purple),
          onPressed: _loadMessages,
          tooltip: 'Yangilash',
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    final name = _partnerProfile?['display_name'] ?? 'juftingiz';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFB7A4F5), Color(0xFF8E79D6)],
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: purple.withValues(alpha: 0.18),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 50,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Birgalikdagi xabarlar',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: darkText,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '$name bilan suhbatingizni birinchi xabar orqali boshlang ✨',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.62),
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnpairedPlaceholder() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(context).scaffoldBackgroundColor,
            Theme.of(context).colorScheme.surface,
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFB9A9F2), Color(0xFF8E79D8)],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: purple.withValues(alpha: 0.18),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.lock_rounded,
                  size: 60,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Maxsus shaxsiy chat',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: darkText,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Chat faqat ulangan ikki foydalanuvchi o‘rtasida xavfsiz ishlaydi. Suhbatingizni boshlash uchun avval juftingizni ulang.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.62),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PairingScreen()),
                  ).then((_) => _initChat());
                },
                icon: const Icon(Icons.people_alt_rounded),
                label: const Text('Juftingizni ulang'),
                style: FilledButton.styleFrom(
                  backgroundColor: purple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateSeparator(String timestamp) {
    DateTime date;
    try {
      date = DateTime.parse(timestamp).toLocal();
    } catch (_) {
      date = DateTime.now();
    }

    final now = DateTime.now();
    final messageDay = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);
    String formattedDate;
    if (messageDay == today) {
      formattedDate = 'Bugun';
    } else if (messageDay == today.subtract(const Duration(days: 1))) {
      formattedDate = 'Kecha';
    } else {
      formattedDate = DateFormat('dd.MM.yyyy').format(date);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            formattedDate,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.68),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> msg, bool isMe) {
    final theme = Theme.of(context);
    final content = msg['content']?.toString();
    final mediaPath = msg['media_url']?.toString();
    final mediaType = msg['media_type']?.toString() ?? 'text';
    final isRead = msg['is_read'] == true;
    final messageId = msg['id'].toString();

    DateTime time;
    try {
      time = DateTime.parse(msg['created_at'].toString()).toLocal();
    } catch (_) {
      time = DateTime.now();
    }
    final timeStr = DateFormat('HH:mm').format(time);

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: isMe ? () => _deleteMessage(messageId) : null,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.76,
          ),
          decoration: BoxDecoration(
            gradient: isMe
                ? const LinearGradient(
                    colors: [Color(0xFFB99EF4), Color(0xFF8E79D8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : LinearGradient(
                    colors: [
                      theme.colorScheme.surface,
                      theme.colorScheme.surfaceContainerLow,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isMe ? 18 : 4),
              bottomRight: Radius.circular(isMe ? 4 : 18),
            ),
            border: Border.all(
              color: isMe
                  ? Colors.white.withValues(alpha: 0.2)
                  : theme.colorScheme.outlineVariant,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: isMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (mediaPath != null && mediaType == 'image') ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: FutureBuilder<String>(
                    future: _resolveMediaUrl(mediaPath),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Icon(
                          Icons.broken_image,
                          color: Colors.white70,
                        );
                      }
                      final signedUrl = snapshot.data;
                      if (signedUrl == null) {
                        return Container(
                          height: 180,
                          alignment: Alignment.center,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: purple,
                          ),
                        );
                      }
                      return GestureDetector(
                        onTap: () => _showFullscreenImage(signedUrl),
                        child: Image.network(
                          signedUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              const Icon(
                                Icons.broken_image,
                                color: Colors.white70,
                              ),
                        ),
                      );
                    },
                  ),
                ),
                if (content != null && content.isNotEmpty)
                  const SizedBox(height: 8),
              ] else if (mediaPath != null && mediaType == 'video') ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isMe
                        ? Colors.white.withValues(alpha: 0.15)
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.play_circle_fill_rounded,
                        color: isMe ? Colors.white : purple,
                        size: 30,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Video lavha',
                        style: TextStyle(
                          color: isMe
                              ? Colors.white
                              : theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (content != null && content.isNotEmpty)
                  const SizedBox(height: 8),
              ],
              if (content != null && content.isNotEmpty)
                Text(
                  content,
                  style: TextStyle(
                    color: isMe ? Colors.white : theme.colorScheme.onSurface,
                    fontSize: 15,
                    height: 1.3,
                  ),
                ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    timeStr,
                    style: TextStyle(
                      color: isMe
                          ? Colors.white70
                          : theme.colorScheme.onSurface.withValues(alpha: 0.56),
                      fontSize: 10,
                    ),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 4),
                    Icon(
                      isRead ? Icons.done_all_rounded : Icons.done_rounded,
                      size: 14,
                      color: isRead ? Colors.cyanAccent : Colors.white70,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFullscreenImage(String url) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: Image.network(url, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 40,
              right: 20,
              child: IconButton(
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 30,
                ),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<String> _resolveMediaUrl(String path) {
    final now = DateTime.now();
    final cached = _signedMediaUrls[path];
    if (cached != null && cached.expiresAt.isAfter(now)) {
      return cached.url;
    }

    final url = supabase.storage
        .from('chat-attachments')
        .createSignedUrl(path, 3600);
    _signedMediaUrls[path] = _CachedSignedUrl(
      url: url,
      expiresAt: now.add(const Duration(minutes: 55)),
    );
    return url;
  }

  Future<String> _resolvePartnerAvatarUrl(String path) {
    final now = DateTime.now();
    final cached = _partnerAvatarUrls[path];
    if (cached != null && cached.expiresAt.isAfter(now)) {
      return cached.url;
    }

    final url = supabase.storage.from('avatars').createSignedUrl(path, 3600);
    _partnerAvatarUrls[path] = _CachedSignedUrl(
      url: url,
      expiresAt: now.add(const Duration(minutes: 55)),
    );
    return url;
  }

  Widget _buildTypingIndicatorBar() {
    final name = _partnerProfile?['display_name'] ?? 'Juftingiz';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: purple),
          ),
          const SizedBox(width: 8),
          Text(
            '$name yozmoqda...',
            style: const TextStyle(
              fontSize: 12,
              color: purple,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageInputField() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.attach_file_rounded, color: purple),
              onPressed: _showMediaOptions,
              tooltip: 'Fayl biriktirish',
            ),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: TextField(
                  controller: _textController,
                  onChanged: _onTextChanged,
                  maxLines: 4,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Xabar yozing...',
                    hintStyle: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.45),
                      fontSize: 14,
                    ),
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _sendingMessage ? null : _sendMessage,
              child: Container(
                padding: const EdgeInsets.all(11),
                decoration: const BoxDecoration(
                  color: purple,
                  shape: BoxShape.circle,
                ),
                child: _sendingMessage
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isSameDay(dynamic dateStr1, dynamic dateStr2) {
    if (dateStr1 == null || dateStr2 == null) return false;
    try {
      final d1 = DateTime.parse(dateStr1.toString());
      final d2 = DateTime.parse(dateStr2.toString());
      return d1.year == d2.year && d1.month == d2.month && d1.day == d2.day;
    } catch (_) {
      return false;
    }
  }
}

class _CachedSignedUrl {
  const _CachedSignedUrl({required this.url, required this.expiresAt});

  final Future<String> url;
  final DateTime expiresAt;
}
