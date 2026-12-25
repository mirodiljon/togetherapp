import 'package:flutter/foundation.dart';
import 'package:together/core/couple_list.dart';

/// The server's side of a shared list, with both phones listening to it.
class FakeCoupleListApi<T extends CoupleItem> implements CoupleListApi<T> {
  FakeCoupleListApi(this.fromRow);

  final T Function(Map<String, dynamic> row) fromRow;
  final Map<String, Map<String, dynamic>> rows = {};
  bool fail = false;
  int listeners = 0;
  int _nextId = 1;
  ValueChanged<T>? _onStored;
  ValueChanged<String>? _onDeleted;

  void _check() {
    if (fail) throw StateError('no network');
  }

  /// What the partner does on the other phone.
  void partnerStores(Map<String, dynamic> row) {
    rows['${row['id']}'] = row;
    _onStored?.call(fromRow(row));
  }

  void partnerDeletes(String id) {
    rows.remove(id);
    _onDeleted?.call(id);
  }

  @override
  Future<List<T>> load() async {
    _check();
    return rows.values.map(fromRow).toList();
  }

  @override
  Future<T> add(Map<String, dynamic> values) async {
    _check();
    final id = 'new-${_nextId++}';
    return fromRow(rows[id] = {'id': id, 'author_id': 'me', ...values});
  }

  @override
  Future<T> update(String id, Map<String, dynamic> values) async {
    _check();
    return fromRow(rows[id] = {...rows[id]!, ...values});
  }

  @override
  Future<void> delete(String id) async {
    _check();
    rows.remove(id);
  }

  @override
  VoidCallback listen({
    required ValueChanged<T> onStored,
    required ValueChanged<String> onDeleted,
  }) {
    listeners++;
    _onStored = onStored;
    _onDeleted = onDeleted;
    return () => listeners--;
  }
}
