import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/couple_changes.dart';
import '../../core/media_files.dart';
import '../../core/photo_picker.dart';

/// A story on its way up. The same object is sent again after a failure, so a
/// lost answer never ends in the same story twice.
class NewStory {
  NewStory({this.photo, required this.caption});

  final NewPhoto? photo;
  final String caption;

  ({String path, String contentType})? _target;
  bool _fileStored = false;
}

abstract interface class StoriesApi {
  /// Our stories that have not run out, oldest first.
  Future<List<Map<String, dynamic>>> active();

  /// A link to a private story photo that works for an hour.
  Future<String> photoLink(String path);

  Future<void> add(NewStory story);

  /// Marks my partner's story seen. Does nothing to my own.
  Future<void> markSeen(String id);

  Future<void> delete(String id, String? path);

  /// Frees rows that have run out. Best effort.
  Future<void> purgeExpired();

  void Function() listen({required VoidCallback onChanged});
}

class SupabaseStoriesApi implements StoriesApi {
  SupabaseStoriesApi(
    this._client, {
    required this.coupleId,
    required this.userId,
  });

  // Story photos live beside memories, in the same private couple folder.
  static const _bucket = 'memories';

  final SupabaseClient _client;
  final String coupleId;
  final String userId;

  @override
  Future<List<Map<String, dynamic>>> active() => _client
      .from('stories')
      .select()
      .eq('couple_id', coupleId)
      .order('created_at', ascending: true);

  @override
  Future<String> photoLink(String path) =>
      _client.storage.from(_bucket).createSignedUrl(path, 3600);

  @override
  Future<void> add(NewStory story) async {
    final photo = story.photo;
    String? path;
    if (photo != null) {
      final target = story._target ??= coupleMediaTarget(
        coupleId: coupleId,
        userId: userId,
        fileName: photo.name,
        now: DateTime.now(),
      );
      path = target.path;
      if (!story._fileStored) {
        try {
          await _client.storage
              .from(_bucket)
              .uploadBinary(
                target.path,
                photo.bytes,
                fileOptions: FileOptions(contentType: target.contentType),
              );
        } on StorageException catch (error) {
          // Already there: only the first answer got lost.
          if (error.statusCode != '409') rethrow;
        }
        story._fileStored = true;
      } else if (await _isAdded(target.path)) {
        return;
      }
    }
    final caption = story.caption.trim();
    await _client.from('stories').insert({
      'couple_id': coupleId,
      'user_id': userId,
      'image_url': path,
      'caption': caption.isEmpty ? null : caption,
    });
  }

  Future<bool> _isAdded(String path) async {
    final rows = await _client
        .from('stories')
        .select('id')
        .eq('image_url', path)
        .limit(1);
    return rows.isNotEmpty;
  }

  @override
  Future<void> markSeen(String id) =>
      _client.rpc('mark_story_seen', params: {'p_story_id': id});

  @override
  Future<void> delete(String id, String? path) async {
    final deleted = await _client
        .from('stories')
        .delete()
        .eq('id', id)
        .select('id');
    if (deleted.isEmpty) throw StateError('The story was not deleted.');
    if (path == null || path.isEmpty) return;
    try {
      await _client.storage.from(_bucket).remove([path]);
    } catch (error) {
      if (kDebugMode) debugPrint('Story file: $error');
    }
  }

  @override
  Future<void> purgeExpired() async {
    try {
      await _client.rpc('delete_expired_stories');
    } catch (error) {
      if (kDebugMode) debugPrint('Story purge: $error');
    }
  }

  @override
  void Function() listen({required VoidCallback onChanged}) {
    final channel = _client
        .channel('v3_stories_$coupleId')
        .onCoupleChanges(
          table: 'stories',
          coupleId: coupleId,
          onStored: (_) => onChanged(),
          onDeleted: (_) => onChanged(),
        )
        .subscribe();
    return () => _client.removeChannel(channel);
  }
}
