import 'dart:async';

import 'package:flutter/foundation.dart';

import 'voice/voice_recording.dart';

/// Where a message is on its way.
enum MessageState { sending, failed, stored }

/// One row of `messages`, or one that is still on its way there.
@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.createdAt,
    this.text = '',
    this.mediaType = 'text',
    this.mediaPath,
    this.duration = Duration.zero,
    this.isRead = false,
    this.readAt,
    this.isImportant = false,
    this.state = MessageState.stored,
  });

  factory ChatMessage.fromRow(Map<String, dynamic> row) {
    return ChatMessage(
      id: row['id'].toString(),
      senderId: row['sender_id']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      text: row['content']?.toString() ?? '',
      mediaType: row['media_type']?.toString() ?? 'text',
      mediaPath: row['media_url']?.toString(),
      duration: Duration(
        milliseconds: (row['media_duration_ms'] as num?)?.toInt() ?? 0,
      ),
      isRead: row['is_read'] == true,
      readAt: DateTime.tryParse(row['read_at']?.toString() ?? '')?.toLocal(),
      isImportant: row['is_important'] == true,
    );
  }

  final String id;
  final String senderId;
  final DateTime createdAt;
  final String text;
  final String mediaType;
  final String? mediaPath;

  /// The length of a voice message.
  final Duration duration;
  final bool isRead;

  /// When the partner read it, if the server keeps that.
  final DateTime? readAt;
  final bool isImportant;
  final MessageState state;

  bool get isImage => mediaType == 'image' && mediaPath != null;
  bool get isVoice => mediaType == 'audio';
  bool get isStored => state == MessageState.stored;

  ChatMessage copyWith({bool? isImportant, MessageState? state}) {
    return ChatMessage(
      id: id,
      senderId: senderId,
      createdAt: createdAt,
      text: text,
      mediaType: mediaType,
      mediaPath: mediaPath,
      duration: duration,
      isRead: isRead,
      readAt: readAt,
      isImportant: isImportant ?? this.isImportant,
      state: state ?? this.state,
    );
  }

  /// Newest first. What is still being sent stays below everything else, also
  /// on a phone whose clock is wrong.
  static int newestFirst(ChatMessage a, ChatMessage b) {
    if (a.isStored != b.isStored) return a.isStored ? 1 : -1;
    final byTime = b.createdAt.compareTo(a.createdAt);
    return byTime != 0 ? byTime : b.id.compareTo(a.id);
  }
}

abstract interface class ChatEvents {
  void onMessage(ChatMessage message);
  void onRemoved(String id);
  void onPartnerTyping(bool typing);
}

abstract interface class ChatConnection {
  Future<void> sendTyping(bool typing);
  Future<void> close();
}

/// What the chat needs from the backend. Tests replace it.
abstract interface class ChatApi {
  ChatConnection connect(ChatEvents events);

  /// Newest first, older than [before] when it is given.
  Future<List<ChatMessage>> page({
    required int limit,
    DateTime? before,
    bool importantOnly = false,
  });
  Future<ChatMessage> sendText(String text);
  Future<ChatMessage> sendImage(Uint8List bytes, String fileName);
  Future<ChatMessage> sendVoice(VoiceNote note);
  Future<void> markRead();
  Future<void> setImportant(String id, bool important);
  Future<void> delete(ChatMessage message);
  Future<String> signedUrl(String path);
  Future<Uint8List> download(String path);
}

class ChatController extends ChangeNotifier implements ChatEvents {
  ChatController(
    this._api, {
    required this.userId,
    this.pageSize = 60,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const maxTextLength = 20000;
  static const deleteWindow = Duration(minutes: 5);
  static const _typingEvery = Duration(seconds: 2);
  static const _typingEnds = Duration(seconds: 3);
  static const _partnerTypingEnds = Duration(seconds: 5);

  /// Links live for an hour.
  static const _linkLifetime = Duration(minutes: 50);

  /// Voice messages that stay in memory, at most half a megabyte each.
  static const _keptSounds = 12;

  final ChatApi _api;
  final String userId;
  final int pageSize;
  final DateTime Function() _now;

  final Map<String, ChatMessage> _byId = {};

  /// Important messages older than the part of the chat that is loaded.
  final Map<String, ChatMessage> _olderImportant = {};
  final Map<String, ({Future<String?> url, DateTime at})> _links = {};
  final Set<String> _deleting = {};

  /// Recordings that are not stored yet, by the id of their message.
  final Map<String, VoiceNote> _notes = {};
  final Map<String, Future<Uint8List>> _sounds = {};

  ChatConnection? _connection;
  List<ChatMessage> _messages = const [];
  Future<void> _sendQueue = Future.value();
  Timer? _typingTimer;
  Timer? _partnerTypingTimer;
  DateTime? _typingSentAt;
  Object? _error;
  int _localId = 0;
  bool _visible = false;
  DateTime? _partnerOpenAt;
  bool _partnerTyping = false;
  bool _importantOnly = false;
  bool _loading = false;
  bool _loadedOnce = false;
  bool _hasMore = false;
  bool _uploading = false;
  bool _disposed = false;

  /// What to show, newest first.
  List<ChatMessage> get messages => _messages;

  /// The id of my newest message the partner has read, so the chat can show a
  /// single "seen" line under it. Null when none of mine is read yet.
  String? get lastReadMineId {
    for (final message in _messages) {
      if (isMine(message) && message.isRead) return message.id;
    }
    return null;
  }

  Object? get error => _error;
  bool get isFirstLoad => !_loadedOnce && _error == null;
  bool get isLoading => _loading;
  bool get hasMore => _hasMore && !_importantOnly;
  bool get importantOnly => _importantOnly;
  bool get partnerTyping => _partnerTyping;
  bool get isUploading => _uploading;
  bool isDeleting(String id) => _deleting.contains(id);
  bool isMine(ChatMessage message) => message.senderId == userId;

  void start() {
    _connection ??= _api.connect(this);
    unawaited(reload());
  }

  /// Whether the person is really looking at the chat. Only then are messages
  /// marked as read.
  void setVisible(bool visible) {
    if (visible == _visible) return;
    _visible = visible;
    if (visible) {
      unawaited(_markRead());
    } else {
      _typing(false);
    }
  }

  /// The last moment the partner's app was open, by the server's clock.
  void setPartnerOpenAt(DateTime? at) {
    if (at == null || at == _partnerOpenAt) return;
    _partnerOpenAt = at;
    _notify();
  }

  /// Whether the message has reached the partner's phone: they had the app open
  /// after it was written.
  bool isDelivered(ChatMessage message) =>
      message.isRead ||
      (message.isStored &&
          (_partnerOpenAt?.isAfter(message.createdAt) ?? false));

  // Loading -------------------------------------------------------------------

  /// Reads the newest part again, also to catch up after the phone slept.
  Future<void> reload() async {
    if (_loading) return;
    _loading = true;
    _error = null;
    _notify();
    try {
      final page = await _api.page(limit: pageSize);
      final full = page.length == pageSize;
      final ids = {for (final message in page) message.id};
      final overlaps = _byId.keys.any(ids.contains);
      if (full && !overlaps) {
        // Too much happened meanwhile: start over instead of leaving a gap.
        _byId.removeWhere((_, message) => message.isStored);
        _hasMore = true;
      } else {
        final from = full ? page.last.createdAt : DateTime(0);
        _byId.removeWhere(
          (id, message) =>
              message.isStored &&
              !ids.contains(id) &&
              !message.createdAt.isBefore(from),
        );
        if (!_loadedOnce || !full) _hasMore = full;
      }
      page.forEach(_put);
      _loadedOnce = true;
    } catch (error) {
      _error = error;
    } finally {
      _loading = false;
      _refresh();
    }
    if (_error == null) await _markRead();
  }

  Future<void> loadOlder() async {
    if (_loading || !hasMore) return;
    final stored = _byId.values.where((message) => message.isStored);
    if (stored.isEmpty) return;
    final oldest = stored
        .map((message) => message.createdAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    _loading = true;
    _notify();
    try {
      final page = await _api.page(limit: pageSize, before: oldest);
      page.forEach(_put);
      _hasMore = page.length == pageSize;
    } catch (error) {
      // The list stays; scrolling further up asks again.
      if (kDebugMode) debugPrint('Older messages: $error');
    } finally {
      _loading = false;
      _refresh();
    }
  }

  /// Shows only important messages, from the whole chat and not just the part
  /// that is loaded.
  Future<void> setImportantOnly(bool value) async {
    if (value == _importantOnly) return;
    _importantOnly = value;
    _refresh();
    if (!value) return;
    try {
      final page = await _api.page(limit: 200, importantOnly: true);
      _olderImportant
        ..clear()
        ..addEntries(page.map((message) => MapEntry(message.id, message)));
    } catch (error) {
      if (kDebugMode) debugPrint('Important messages: $error');
    }
    _refresh();
  }

  Future<void> _markRead() async {
    if (!_visible) return;
    final unread = _byId.values.any(
      (message) => !isMine(message) && !message.isRead,
    );
    if (!unread) return;
    try {
      await _api.markRead();
    } catch (error) {
      if (kDebugMode) debugPrint('Read receipts: $error');
    }
  }

  // Events --------------------------------------------------------------------

  @override
  void onMessage(ChatMessage message) {
    if (_disposed) return;
    if (isMine(message) &&
        !_byId.containsKey(message.id) &&
        _byId.values.any(
          (other) =>
              other.state == MessageState.sending &&
              other.mediaType == message.mediaType &&
              other.text == message.text &&
              other.duration == message.duration,
        )) {
      return; // The answer to the insert puts it in place of the waiting one.
    }
    _put(message);
    if (!isMine(message)) {
      _partnerTyping = false;
      unawaited(_markRead());
    }
    _refresh();
  }

  @override
  void onRemoved(String id) {
    _byId.remove(id);
    _olderImportant.remove(id);
    _refresh();
  }

  @override
  void onPartnerTyping(bool typing) {
    if (_disposed) return;
    _partnerTypingTimer?.cancel();
    if (typing) {
      // In case "stopped" never arrives.
      _partnerTypingTimer = Timer(
        _partnerTypingEnds,
        () => onPartnerTyping(false),
      );
    }
    if (typing == _partnerTyping) return;
    _partnerTyping = typing;
    _notify();
  }

  // Sending -------------------------------------------------------------------

  static bool isTooLong(String text) => text.runes.length > maxTextLength;

  /// Shows the message at once and sends it. Messages go out one by one, in
  /// the order they were written.
  Future<void> sendText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return Future.value();
    _typing(false);
    return _send(
      ChatMessage(
        id: 'local-${_localId++}',
        senderId: userId,
        createdAt: _now(),
        text: trimmed,
        state: MessageState.sending,
      ),
    );
  }

  /// Like [sendText], for a recording.
  Future<void> sendVoice(VoiceNote note) {
    final message = ChatMessage(
      id: 'local-${_localId++}',
      senderId: userId,
      createdAt: _now(),
      mediaType: 'audio',
      duration: note.duration,
      state: MessageState.sending,
    );
    _notes[message.id] = note;
    return _send(message);
  }

  Future<void> _send(ChatMessage message) {
    _byId[message.id] = message;
    _refresh();
    return _queue(message);
  }

  Future<void> retry(String id) {
    final message = _byId[id];
    if (message == null || message.state != MessageState.failed) {
      return Future.value();
    }
    return _send(message.copyWith(state: MessageState.sending));
  }

  /// Drops a message that could not be sent.
  void discard(String id) {
    if (_byId[id]?.state != MessageState.failed) return;
    _byId.remove(id);
    _notes.remove(id);
    _refresh();
  }

  Future<void> _queue(ChatMessage message) {
    return _sendQueue = _sendQueue.then((_) async {
      try {
        final note = _notes[message.id];
        final stored = note == null
            ? await _api.sendText(message.text)
            : await _api.sendVoice(note);
        _byId.remove(message.id);
        _notes.remove(message.id);
        final path = stored.mediaPath;
        if (note != null && path != null) {
          _keepSound(path, Future.value(note.bytes));
        }
        _put(stored);
      } catch (error) {
        if (kDebugMode) debugPrint('Sending: $error');
        _byId[message.id] = message.copyWith(state: MessageState.failed);
      }
      _refresh();
    });
  }

  /// Throws when the picture was not sent.
  Future<void> sendImage(Uint8List bytes, String fileName) async {
    if (_uploading) return;
    _uploading = true;
    _notify();
    try {
      _put(await _api.sendImage(bytes, fileName));
    } finally {
      _uploading = false;
      _refresh();
    }
  }

  void textChanged(String text) {
    if (text.trim().isEmpty) {
      _typing(false);
      return;
    }
    final last = _typingSentAt;
    if (last == null || _now().difference(last) > _typingEvery) _typing(true);
    _typingTimer?.cancel();
    _typingTimer = Timer(_typingEnds, () => _typing(false));
  }

  void _typing(bool typing) {
    if (typing) {
      _typingSentAt = _now();
    } else {
      _typingTimer?.cancel();
      if (_typingSentAt == null) return;
      _typingSentAt = null;
    }
    unawaited(
      _connection?.sendTyping(typing).catchError((Object error) {
        if (kDebugMode) debugPrint('Typing: $error');
      }),
    );
  }

  // Actions -------------------------------------------------------------------

  bool canDelete(ChatMessage message) =>
      message.isStored &&
      isMine(message) &&
      _now().difference(message.createdAt) <= deleteWindow;

  Future<void> setImportant(ChatMessage message, bool important) async {
    await _api.setImportant(message.id, important);
    final changed = (_byId[message.id] ?? message).copyWith(
      isImportant: important,
    );
    if (_byId.containsKey(message.id)) _byId[message.id] = changed;
    if (_olderImportant.containsKey(message.id)) {
      _olderImportant[message.id] = changed;
    }
    _refresh();
  }

  Future<void> delete(ChatMessage message) async {
    if (!_deleting.add(message.id)) return;
    _notify();
    try {
      await _api.delete(message);
      _byId.remove(message.id);
      _olderImportant.remove(message.id);
    } finally {
      _deleting.remove(message.id);
      _refresh();
    }
  }

  /// The link to a private picture, or null when it cannot be opened now.
  Future<String?> linkFor(String path) {
    final known = _links[path];
    if (known != null && _now().difference(known.at) < _linkLifetime) {
      return known.url;
    }
    final link = _api.signedUrl(path).then<String?>((url) => url).catchError((
      Object error,
    ) {
      if (kDebugMode) debugPrint('Picture link: $error');
      _links.remove(path);
      return null;
    });
    _links[path] = (url: link, at: _now());
    return link;
  }

  /// The sound of a stored voice message. It is downloaded once.
  Future<Uint8List> soundOf(ChatMessage message) {
    final path = message.mediaPath;
    if (path == null) throw StateError('The recording has no file.');
    final known = _sounds[path];
    if (known != null) return known;
    final sound = _api.download(path);
    _keepSound(path, sound);
    // A failed download is tried again at the next tap.
    unawaited(
      sound.then<void>(
        (_) {},
        onError: (Object _) {
          _sounds.remove(path);
        },
      ),
    );
    return sound;
  }

  void _keepSound(String path, Future<Uint8List> sound) {
    _sounds[path] = sound;
    if (_sounds.length > _keptSounds) _sounds.remove(_sounds.keys.first);
  }

  // State ---------------------------------------------------------------------

  void _put(ChatMessage message) {
    _byId[message.id] = message;
    if (_olderImportant.containsKey(message.id)) {
      _olderImportant[message.id] = message;
    }
  }

  void _refresh() {
    final shown = _importantOnly
        ? <String, ChatMessage>{
            ..._olderImportant,
            ..._byId,
          }.values.where((message) => message.isImportant)
        : _byId.values;
    _messages = shown.toList()..sort(ChatMessage.newestFirst);
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _typing(false);
    _disposed = true;
    _typingTimer?.cancel();
    _partnerTypingTimer?.cancel();
    unawaited(_connection?.close());
    super.dispose();
  }
}
