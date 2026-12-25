import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One row of `shared_diary_entries`.
@immutable
class DiaryEntry {
  const DiaryEntry({
    required this.id,
    required this.authorId,
    required this.title,
    required this.body,
    required this.date,
    required this.createdAt,
  });

  factory DiaryEntry.fromRow(Map<String, dynamic> row) {
    final created =
        DateTime.tryParse(row['created_at']?.toString() ?? '')?.toLocal() ??
        DateTime.now();
    return DiaryEntry(
      id: row['id'].toString(),
      authorId: row['author_id']?.toString() ?? '',
      title: row['title']?.toString().trim() ?? '',
      body: row['body']?.toString() ?? '',
      date: DateTime.tryParse(row['entry_date']?.toString() ?? '') ?? created,
      createdAt: created,
    );
  }

  final String id;
  final String authorId;
  final String title;
  final String body;

  /// The day the entry is about, chosen by its author.
  final DateTime date;
  final DateTime createdAt;

  /// Newest day first, and within a day the newest entry first.
  static int newestFirst(DiaryEntry a, DiaryEntry b) {
    final byDay = b.date.compareTo(a.date);
    if (byDay != 0) return byDay;
    final byTime = b.createdAt.compareTo(a.createdAt);
    return byTime != 0 ? byTime : b.id.compareTo(a.id);
  }
}

/// What the author typed.
@immutable
class DiaryDraft {
  const DiaryDraft({
    required this.title,
    required this.body,
    required this.date,
  });

  final String title;
  final String body;
  final DateTime date;
}

sealed class DiaryChange {
  const DiaryChange();
}

class DiaryEntryStored extends DiaryChange {
  const DiaryEntryStored(this.entry);
  final DiaryEntry entry;
}

class DiaryEntryRemoved extends DiaryChange {
  const DiaryEntryRemoved(this.id);
  final String id;
}

abstract class DiaryApi {
  Future<List<DiaryEntry>> load({required int offset, required int limit});
  Future<DiaryEntry> add(DiaryDraft draft);
  Future<DiaryEntry> update(String id, DiaryDraft draft);
  Future<void> delete(String id);

  /// Calls [onChange] for changes by either person until the result is called.
  VoidCallback listen(ValueChanged<DiaryChange> onChange);
}

/// The diary the two people write together.
class DiaryController extends ChangeNotifier {
  DiaryController(this._api, {this.pageSize = 40});

  final DiaryApi _api;
  final int pageSize;

  final Map<String, DiaryEntry> _byId = {};
  List<DiaryEntry> _entries = const [];
  VoidCallback? _stopListening;
  Object? _error;
  bool _loading = false;
  bool _loadedOnce = false;
  bool _hasMore = false;
  bool _disposed = false;

  List<DiaryEntry> get entries => _entries;
  Object? get error => _error;
  bool get isFirstLoad => !_loadedOnce && _error == null;
  bool get hasMore => _hasMore;
  bool get isLoading => _loading;

  void start() {
    _stopListening ??= _api.listen(_apply);
    unawaited(reload());
  }

  Future<void> reload() async {
    if (_loading) return;
    _loading = true;
    _error = null;
    _changed();
    try {
      final page = await _api.load(offset: 0, limit: pageSize);
      _byId
        ..clear()
        ..addEntries(page.map((entry) => MapEntry(entry.id, entry)));
      _hasMore = page.length == pageSize;
      _loadedOnce = true;
    } catch (error) {
      _error = error;
    } finally {
      _loading = false;
      _sort();
    }
  }

  Future<void> loadMore() async {
    if (_loading || !_hasMore) return;
    _loading = true;
    _changed();
    try {
      final page = await _api.load(offset: _byId.length, limit: pageSize);
      for (final entry in page) {
        _byId[entry.id] = entry;
      }
      _hasMore = page.length == pageSize;
    } catch (error) {
      // What is already on screen stays; scrolling again retries.
      if (kDebugMode) debugPrint('Diary: $error');
    } finally {
      _loading = false;
      _sort();
    }
  }

  /// Stores a new entry, or the changes to [id]. Throws when it was not stored.
  Future<void> save(DiaryDraft draft, {String? id}) async {
    final entry = id == null
        ? await _api.add(draft)
        : await _api.update(id, draft);
    _apply(DiaryEntryStored(entry));
  }

  Future<void> delete(String id) async {
    await _api.delete(id);
    _apply(DiaryEntryRemoved(id));
  }

  void _apply(DiaryChange change) {
    switch (change) {
      case DiaryEntryStored(:final entry):
        _byId[entry.id] = entry;
      case DiaryEntryRemoved(:final id):
        _byId.remove(id);
    }
    _sort();
  }

  void _sort() {
    _entries = _byId.values.toList()..sort(DiaryEntry.newestFirst);
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopListening?.call();
    super.dispose();
  }
}

class SupabaseDiaryApi implements DiaryApi {
  SupabaseDiaryApi(this._client, {required this.coupleId, required this.userId});

  static const _table = 'shared_diary_entries';
  static const _columns = 'id,author_id,title,body,entry_date,created_at';

  final SupabaseClient _client;
  final String coupleId;
  final String userId;

  @override
  Future<List<DiaryEntry>> load({
    required int offset,
    required int limit,
  }) async {
    final rows = await _client
        .from(_table)
        .select(_columns)
        .eq('couple_id', coupleId)
        .order('entry_date', ascending: false)
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .range(offset, offset + limit - 1);
    return rows.map(DiaryEntry.fromRow).toList();
  }

  static Map<String, dynamic> _values(DiaryDraft draft) => {
    'title': draft.title,
    'body': draft.body,
    'entry_date': DateFormat('yyyy-MM-dd', 'en').format(draft.date),
  };

  @override
  Future<DiaryEntry> add(DiaryDraft draft) async {
    final row = await _client
        .from(_table)
        .insert({
          'couple_id': coupleId,
          'author_id': userId,
          ..._values(draft),
        })
        .select(_columns)
        .single();
    return DiaryEntry.fromRow(row);
  }

  @override
  Future<DiaryEntry> update(String id, DiaryDraft draft) async {
    final row = await _client
        .from(_table)
        .update({
          ..._values(draft),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .eq('author_id', userId)
        .select(_columns)
        .single();
    return DiaryEntry.fromRow(row);
  }

  @override
  Future<void> delete(String id) async {
    await _client
        .from(_table)
        .delete()
        .eq('id', id)
        .eq('author_id', userId)
        .select('id')
        .single();
  }

  @override
  VoidCallback listen(ValueChanged<DiaryChange> onChange) {
    final channel = _client.channel('shared_diary_$coupleId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: _table,
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'couple_id',
          value: coupleId,
        ),
        callback: (payload) {
          if (payload.eventType == PostgresChangeEvent.delete) {
            final id = payload.oldRecord['id'];
            if (id != null) onChange(DiaryEntryRemoved(id.toString()));
          } else if (payload.newRecord['id'] != null) {
            onChange(DiaryEntryStored(DiaryEntry.fromRow(payload.newRecord)));
          }
        },
      )
      ..subscribe();
    return () => unawaited(_client.removeChannel(channel));
  }
}
