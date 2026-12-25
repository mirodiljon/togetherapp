import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

@immutable
class NoteItem {
  const NoteItem({
    required this.id,
    required this.text,
    required this.createdAt,
  });

  factory NoteItem.fromJson(Map<String, dynamic> json) {
    return NoteItem(
      id:
          json['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      text: json['text'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  final String id;
  final String text;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
  };
}

/// Notes only this person sees. They are kept on this phone and never sent.
class PrivateNotesController extends ChangeNotifier {
  PrivateNotesController(this.userId, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  // Versions before accounts were separated kept everybody's notes here.
  static const _legacyKey = 'together_notes_v1';

  final String userId;
  final DateTime Function() _now;

  List<NoteItem> _notes = const [];
  bool _loaded = false;
  bool _disposed = false;
  Object? _error;

  List<NoteItem> get notes => _notes;
  bool get isLoaded => _loaded;
  Object? get error => _error;

  String get _key => 'together_notes_v1_$userId';

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final own = prefs.getStringList(_key);
      final legacy = own == null ? prefs.getStringList(_legacyKey) : null;
      final raw = own ?? legacy ?? const <String>[];
      _notes = [for (final (i, value) in raw.indexed) _read(value, i)];
      if (legacy != null) {
        await _write(_notes);
        await prefs.remove(_legacyKey);
      }
      _error = null;
    } catch (error) {
      _error = error;
    }
    _loaded = true;
    if (!_disposed) notifyListeners();
  }

  NoteItem _read(String value, int index) {
    try {
      final decoded = jsonDecode(value);
      if (decoded is Map) {
        return NoteItem.fromJson(Map<String, dynamic>.from(decoded));
      }
    } on FormatException {
      // The first version stored the bare text.
    }
    final now = _now();
    return NoteItem(
      id: '${now.microsecondsSinceEpoch}-$index',
      text: value,
      createdAt: now,
    );
  }

  Future<void> save(String text, {String? id}) async {
    final old = id == null ? -1 : _notes.indexWhere((note) => note.id == id);
    if (old == -1) {
      final now = _now();
      await _store([
        NoteItem(
          id: now.microsecondsSinceEpoch.toString(),
          text: text,
          createdAt: now,
        ),
        ..._notes,
      ]);
    } else {
      await _store([
        for (final note in _notes)
          note.id == id
              ? NoteItem(id: note.id, text: text, createdAt: note.createdAt)
              : note,
      ]);
    }
  }

  Future<void> delete(String id) =>
      _store(_notes.where((note) => note.id != id).toList());

  /// The list on screen changes only after the phone has stored it.
  Future<void> _store(List<NoteItem> next) async {
    await _write(next);
    _notes = next;
    if (!_disposed) notifyListeners();
  }

  Future<void> _write(List<NoteItem> notes) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = await prefs.setStringList(
      _key,
      notes.map((note) => jsonEncode(note.toJson())).toList(),
    );
    if (!stored) throw StateError('The notes were not stored.');
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
