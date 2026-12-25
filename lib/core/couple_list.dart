import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'couple_changes.dart';

/// A row of a short list that the two people keep together.
abstract interface class CoupleItem {
  String get id;
}

abstract class CoupleListApi<T extends CoupleItem> {
  Future<List<T>> load();
  Future<T> add(Map<String, dynamic> values);
  Future<T> update(String id, Map<String, dynamic> values);
  Future<void> delete(String id);

  /// Reports changes by either person until the result is called.
  VoidCallback listen({
    required ValueChanged<T> onStored,
    required ValueChanged<String> onDeleted,
  });
}

/// A list small enough to be on the phone as a whole: dates, wishes.
class CoupleListController<T extends CoupleItem> extends ChangeNotifier {
  CoupleListController(this._api);

  final CoupleListApi<T> _api;
  final Map<String, T> _byId = {};
  VoidCallback? _stopListening;
  Object? _error;
  bool _loading = false;
  bool _loadedOnce = false;
  bool _disposed = false;

  /// In no particular order.
  Iterable<T> get items => _byId.values;
  Object? get error => _error;
  bool get isLoaded => _loadedOnce;
  bool get isFirstLoad => !_loadedOnce && _error == null;

  void start() {
    _stopListening ??= _api.listen(onStored: _store, onDeleted: _remove);
    unawaited(reload());
  }

  Future<void> reload() async {
    if (_loading) return;
    _loading = true;
    try {
      final items = await _api.load();
      _byId
        ..clear()
        ..addEntries(items.map((item) => MapEntry(item.id, item)));
      _error = null;
      _loadedOnce = true;
    } catch (error) {
      _error = error;
    } finally {
      _loading = false;
      _changed();
    }
  }

  /// Stores a new item, or the changes to [id]. Throws when it was not stored.
  Future<void> save(Map<String, dynamic> values, {String? id}) async {
    _store(id == null ? await _api.add(values) : await _api.update(id, values));
  }

  Future<void> delete(String id) async {
    await _api.delete(id);
    _remove(id);
  }

  void _store(T item) {
    _byId[item.id] = item;
    _changed();
  }

  void _remove(String id) {
    if (_byId.remove(id) != null) _changed();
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

class SupabaseCoupleListApi<T extends CoupleItem> implements CoupleListApi<T> {
  SupabaseCoupleListApi(
    this._client, {
    required this.table,
    required this.columns,
    required this.fromRow,
    required this.coupleId,
    required this.userId,
  });

  /// More than two people will ever type in, and a stop for anything else.
  static const _limit = 500;

  final SupabaseClient _client;
  final String table;
  final String columns;
  final T Function(Map<String, dynamic> row) fromRow;
  final String coupleId;
  final String userId;

  @override
  Future<List<T>> load() async {
    final rows = await _client
        .from(table)
        .select(columns)
        .eq('couple_id', coupleId)
        .order('created_at', ascending: false)
        .limit(_limit);
    return rows.map(fromRow).toList();
  }

  @override
  Future<T> add(Map<String, dynamic> values) async {
    return fromRow(
      await _client
          .from(table)
          .insert({...values, 'couple_id': coupleId, 'author_id': userId})
          .select(columns)
          .single(),
    );
  }

  @override
  Future<T> update(String id, Map<String, dynamic> values) async {
    return fromRow(
      await _client
          .from(table)
          .update(values)
          .eq('id', id)
          .select(columns)
          .single(),
    );
  }

  @override
  Future<void> delete(String id) async {
    // No row back means that the partner was faster, which is just as good.
    await _client.from(table).delete().eq('id', id);
  }

  @override
  VoidCallback listen({
    required ValueChanged<T> onStored,
    required ValueChanged<String> onDeleted,
  }) {
    final channel = _client.channel('${table}_$coupleId')
      ..onCoupleChanges(
        table: table,
        coupleId: coupleId,
        onStored: (row) {
          if (row['id'] != null) onStored(fromRow(row));
        },
        onDeleted: (key) {
          if (key['id'] != null) onDeleted('${key['id']}');
        },
      )
      ..subscribe();
    return () => unawaited(_client.removeChannel(channel));
  }
}
