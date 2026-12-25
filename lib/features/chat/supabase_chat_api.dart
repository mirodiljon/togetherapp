import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/media_files.dart';
import 'chat_controller.dart';

class SupabaseChatApi implements ChatApi {
  SupabaseChatApi(this._client, {required this.coupleId, required this.userId});

  static const _bucket = 'chat-attachments';

  final SupabaseClient _client;
  final String coupleId;
  final String userId;

  @override
  ChatConnection connect(ChatEvents events) {
    final channel = _client.channel('v3_chat_$coupleId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'couple_id',
          value: coupleId,
        ),
        callback: (payload) {
          if (payload.eventType == PostgresChangeEvent.delete) {
            final id = payload.oldRecord['id'];
            if (id != null) events.onRemoved(id.toString());
          } else if (payload.newRecord['id'] != null) {
            events.onMessage(ChatMessage.fromRow(payload.newRecord));
          }
        },
      )
      ..onBroadcast(
        event: 'typing',
        callback: (payload) {
          if (payload['sender_id']?.toString() == userId) return;
          events.onPartnerTyping(payload['is_typing'] == true);
        },
      )
      ..subscribe();
    return _SupabaseChatConnection(_client, channel, userId);
  }

  @override
  Future<List<ChatMessage>> page({
    required int limit,
    DateTime? before,
    bool importantOnly = false,
  }) async {
    var query = _client.from('messages').select().eq('couple_id', coupleId);
    if (before != null) {
      query = query.lt('created_at', before.toUtc().toIso8601String());
    }
    if (importantOnly) query = query.eq('is_important', true);
    final rows = await query.order('created_at', ascending: false).limit(limit);
    return rows.map(ChatMessage.fromRow).toList();
  }

  Future<ChatMessage> _insert(Map<String, dynamic> values) async {
    final row = await _client
        .from('messages')
        .insert({'couple_id': coupleId, 'sender_id': userId, ...values})
        .select()
        .single();
    return ChatMessage.fromRow(row);
  }

  @override
  Future<ChatMessage> sendText(String text) =>
      _insert({'content': text, 'media_type': 'text'});

  @override
  Future<ChatMessage> sendImage(Uint8List bytes, String fileName) async {
    final target = coupleMediaTarget(
      coupleId: coupleId,
      userId: userId,
      fileName: fileName,
      now: DateTime.now(),
    );
    await _client.storage
        .from(_bucket)
        .uploadBinary(
          target.path,
          bytes,
          fileOptions: FileOptions(contentType: target.contentType),
        );
    try {
      return await _insert({'media_type': 'image', 'media_url': target.path});
    } catch (_) {
      await _removeFile(target.path);
      rethrow;
    }
  }

  @override
  Future<void> markRead() => _client.rpc<void>(
    'mark_messages_as_read',
    params: {'p_couple_id': coupleId},
  );

  @override
  Future<void> setImportant(String id, bool important) async {
    final changed = await _client.rpc<dynamic>(
      'set_message_important',
      params: {'p_message_id': id, 'p_is_important': important},
    );
    if (changed != true) throw StateError('The message was not changed.');
  }

  @override
  Future<void> delete(ChatMessage message) async {
    // The database skips rows it does not allow without an error.
    final deleted = await _client
        .from('messages')
        .delete()
        .eq('id', message.id)
        .select('id');
    if (deleted.isEmpty) throw StateError('The message was not deleted.');
    final path = message.mediaPath;
    if (path != null) await _removeFile(path);
  }

  Future<void> _removeFile(String path) async {
    try {
      await _client.storage.from(_bucket).remove([path]);
    } catch (error) {
      if (kDebugMode) debugPrint('Removing a file: $error');
    }
  }

  @override
  Future<String> signedUrl(String path) =>
      _client.storage.from(_bucket).createSignedUrl(path, 3600);
}

class _SupabaseChatConnection implements ChatConnection {
  _SupabaseChatConnection(this._client, this._channel, this._userId);

  final SupabaseClient _client;
  final RealtimeChannel _channel;
  final String _userId;

  @override
  Future<void> sendTyping(bool typing) async {
    await _channel.sendBroadcastMessage(
      event: 'typing',
      payload: {'sender_id': _userId, 'is_typing': typing},
    );
  }

  @override
  Future<void> close() async {
    await _client.removeChannel(_channel);
  }
}
