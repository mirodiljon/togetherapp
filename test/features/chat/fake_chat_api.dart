import 'dart:async';
import 'dart:typed_data';

import 'package:together/features/chat/chat_controller.dart';
import 'package:together/features/chat/voice/voice_recording.dart';

class FakeChatApi implements ChatApi, ChatConnection {
  static final noon = DateTime(2026, 12, 25, 12);

  final List<ChatMessage> rows = [];
  final List<String> sent = [];
  final List<bool> typing = [];
  late ChatEvents events;
  Completer<void>? sendGate;
  bool failSends = false;
  bool failPages = false;
  bool failLinks = false;
  bool failDownloads = false;
  bool refuseDeletes = false;
  bool echoSends = false;
  int markReadCalls = 0;
  int linkCalls = 0;
  int downloads = 0;
  int _next = 0;

  ChatMessage store(
    String text, {
    required String from,
    int minutesAgo = 0,
    bool star = false,
    bool read = false,
    DateTime? readAt,
  }) {
    final message = ChatMessage(
      id: 'row-${_next++}',
      senderId: from,
      createdAt: noon.subtract(Duration(minutes: minutesAgo)),
      text: text,
      isImportant: star,
      isRead: read || readAt != null,
      readAt: readAt,
    );
    rows.add(message);
    return message;
  }

  ChatMessage storeVoice({
    required String from,
    int seconds = 7,
    int minutesAgo = 0,
    bool read = false,
  }) {
    final id = 'row-${_next++}';
    final message = ChatMessage(
      id: id,
      senderId: from,
      createdAt: noon.subtract(Duration(minutes: minutesAgo)),
      mediaType: 'audio',
      mediaPath: '$id.m4a',
      duration: Duration(seconds: seconds),
      isRead: read,
    );
    rows.add(message);
    return message;
  }

  void arrive(ChatMessage message) => events.onMessage(message);

  @override
  ChatConnection connect(ChatEvents events) {
    this.events = events;
    return this;
  }

  @override
  Future<List<ChatMessage>> page({
    required int limit,
    DateTime? before,
    bool importantOnly = false,
  }) async {
    if (failPages) throw StateError('no page');
    final found = [
      for (final row in rows)
        if (before == null || row.createdAt.isBefore(before))
          if (!importantOnly || row.isImportant) row,
    ]..sort(ChatMessage.newestFirst);
    return found.take(limit).toList();
  }

  @override
  Future<ChatMessage> sendText(String text) async {
    if (failSends) throw StateError('not sent');
    final message = ChatMessage(
      id: 'row-${_next++}',
      senderId: 'me',
      createdAt: noon.add(Duration(seconds: _next)),
      text: text,
    );
    if (echoSends) events.onMessage(message);
    await sendGate?.future;
    sent.add(text);
    rows.add(message);
    return message;
  }

  @override
  Future<ChatMessage> sendVoice(VoiceNote note) async {
    if (failSends) throw StateError('not sent');
    final id = 'row-${_next++}';
    final message = ChatMessage(
      id: id,
      senderId: 'me',
      createdAt: noon.add(Duration(seconds: _next)),
      mediaType: 'audio',
      mediaPath: '$id.m4a',
      duration: note.duration,
    );
    if (echoSends) events.onMessage(message);
    await sendGate?.future;
    sent.add('voice ${note.duration.inSeconds}');
    rows.add(message);
    return message;
  }

  @override
  Future<Uint8List> download(String path) async {
    downloads++;
    if (failDownloads) throw StateError('no file');
    return Uint8List.fromList(path.codeUnits);
  }

  @override
  Future<ChatMessage> sendImage(Uint8List bytes, String fileName) =>
      throw UnimplementedError();

  @override
  Future<void> markRead() async => markReadCalls++;

  @override
  Future<void> setImportant(String id, bool important) async {
    final index = rows.indexWhere((row) => row.id == id);
    rows[index] = rows[index].copyWith(isImportant: important);
  }

  @override
  Future<void> delete(ChatMessage message) async {
    if (refuseDeletes) throw StateError('refused');
    rows.removeWhere((row) => row.id == message.id);
  }

  @override
  Future<String> signedUrl(String path) async {
    linkCalls++;
    if (failLinks) throw StateError('no link');
    return 'https://files/$path';
  }

  @override
  Future<void> sendTyping(bool typing) async => this.typing.add(typing);

  @override
  Future<void> close() async {}
}
