import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/couple_changes.dart';
import '../../core/media_files.dart';
import '../../core/photo_picker.dart';

/// A photo on its way to the server. The same object is sent again after a
/// failure, so a lost answer never ends in the same memory twice.
class NewMemory {
  NewMemory({required this.photo, required this.caption, required this.date});

  final NewPhoto photo;
  final String caption;
  final DateTime date;

  ({String path, String contentType})? _target;
  bool _fileStored = false;
}

abstract interface class MemoriesApi {
  /// The newest [limit] memories.
  Future<List<Map<String, dynamic>>> newest(int limit);

  /// A link to the private photo that works for an hour.
  Future<String> photoLink(String path);

  Future<void> add(NewMemory memory);

  /// Forgets a memory that could not be added.
  Future<void> giveUp(NewMemory memory);

  Future<void> setFavorite(String id, bool favorite);
  Future<void> delete(String id, String path);

  /// Tells about changes until the returned function is called.
  void Function() listen({
    required VoidCallback onStored,
    required void Function(Object? id) onDeleted,
  });
}

class SupabaseMemoriesApi implements MemoriesApi {
  SupabaseMemoriesApi(
    this._client, {
    required this.coupleId,
    required this.userId,
  });

  static const _bucket = 'memories';

  final SupabaseClient _client;
  final String coupleId;
  final String userId;

  @override
  Future<List<Map<String, dynamic>>> newest(int limit) => _client
      .from('memories')
      .select()
      .eq('couple_id', coupleId)
      .order('memory_date', ascending: false)
      .order('created_at', ascending: false)
      .limit(limit);

  @override
  Future<String> photoLink(String path) =>
      _client.storage.from(_bucket).createSignedUrl(path, 3600);

  @override
  Future<void> add(NewMemory memory) async {
    final target = memory._target ??= coupleMediaTarget(
      coupleId: coupleId,
      userId: userId,
      fileName: memory.photo.name,
      now: DateTime.now(),
    );
    if (!memory._fileStored) {
      try {
        await _client.storage
            .from(_bucket)
            .uploadBinary(
              target.path,
              memory.photo.bytes,
              fileOptions: FileOptions(contentType: target.contentType),
            );
      } on StorageException catch (error) {
        // The file is there already: only the first answer got lost.
        if (error.statusCode != '409') rethrow;
      }
      memory._fileStored = true;
    } else if (await _isAdded(target.path)) {
      return;
    }
    final caption = memory.caption.trim();
    await _client.from('memories').insert({
      'couple_id': coupleId,
      'user_id': userId,
      'image_url': target.path,
      'caption': caption.isEmpty ? null : caption,
      'memory_date': memory.date.toUtc().toIso8601String(),
    });
  }

  Future<bool> _isAdded(String path) async {
    final rows = await _client
        .from('memories')
        .select('id')
        .eq('image_url', path)
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<void> giveUp(NewMemory memory) async {
    final path = memory._target?.path;
    if (path == null || !memory._fileStored) return;
    try {
      // The photo of a memory that did get through has to stay.
      if (!await _isAdded(path)) await _removeFile(path);
    } catch (error) {
      if (kDebugMode) debugPrint('Memory file: $error');
    }
  }

  @override
  Future<void> setFavorite(String id, bool favorite) async {
    // The database skips rows it does not allow without an error.
    final changed = await _client
        .from('memories')
        .update({'is_favorite': favorite})
        .eq('id', id)
        .select('id');
    if (changed.isEmpty) throw StateError('The memory was not changed.');
  }

  @override
  Future<void> delete(String id, String path) async {
    // The row goes first: a row without its file would show as broken.
    final deleted = await _client
        .from('memories')
        .delete()
        .eq('id', id)
        .select('id');
    if (deleted.isEmpty) throw StateError('The memory was not deleted.');
    if (path.isEmpty) return;
    try {
      await _removeFile(path);
    } catch (error) {
      if (kDebugMode) debugPrint('Memory file: $error');
    }
  }

  Future<void> _removeFile(String path) =>
      _client.storage.from(_bucket).remove([path]);

  @override
  void Function() listen({
    required VoidCallback onStored,
    required void Function(Object? id) onDeleted,
  }) {
    final channel = _client
        .channel('v3_memories_$coupleId')
        .onCoupleChanges(
          table: 'memories',
          coupleId: coupleId,
          onStored: (_) => onStored(),
          onDeleted: (key) => onDeleted(key['id']),
        )
        .subscribe();
    return () => _client.removeChannel(channel);
  }
}
