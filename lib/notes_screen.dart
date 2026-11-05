import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NoteItem {
  final String id;
  final String text;
  final DateTime createdAt;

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

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
  };
}

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final List<NoteItem> _notes = [];
  bool _isLoading = true;
  bool _isSaving = false;

  String get _storageKey =>
      'together_notes_v1_${Supabase.instance.client.auth.currentUser?.id ?? 'guest'}';

  @override
  void initState() {
    super.initState();
    _loadNotes();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadNotes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedNotes = prefs.getStringList(_storageKey);
      final legacyNotes = savedNotes == null
          ? prefs.getStringList('together_notes_v1')
          : null;
      final raw = savedNotes ?? legacyNotes ?? <String>[];
      final isLegacyStorage = legacyNotes != null;
      var needsMigration = false;
      final loaded = raw.indexed.map((entry) {
        final (index, value) = entry;
        try {
          final decoded = jsonDecode(value);
          if (decoded is Map) {
            return NoteItem.fromJson(Map<String, dynamic>.from(decoded));
          }
        } on FormatException {
          needsMigration = true;
        }
        return NoteItem(
          id: '${DateTime.now().microsecondsSinceEpoch}-$index',
          text: value,
          createdAt: DateTime.now(),
        );
      }).toList();

      if (!mounted) return;
      setState(() {
        _notes
          ..clear()
          ..addAll(loaded);
        _isLoading = false;
      });
      if (needsMigration || isLegacyStorage) await _saveNotes();
      if (isLegacyStorage) await prefs.remove('together_notes_v1');
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Eslatmalarni ochib bo‘lmadi: $error')),
      );
    }
  }

  Future<void> _saveNotes() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _storageKey,
      _notes.map((note) => jsonEncode(note.toJson())).toList(),
    );
  }

  Future<void> _deleteNote(int index) async {
    final deleted = _notes[index];
    setState(() {
      _notes.removeAt(index);
    });

    try {
      await _saveNotes();
    } catch (error) {
      if (!mounted) return;
      setState(() => _notes.insert(index, deleted));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Eslatmani o‘chirib bo‘lmadi: $error')),
      );
    }
  }

  Future<void> _openComposer() async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: const Text('Yangi eslatma'),
          content: TextField(
            controller: controller,
            maxLines: 5,
            minLines: 3,
            decoration: const InputDecoration(
              hintText: 'O‘ylaganingizni yozing...',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Bekor qilish'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Saqlash'),
            ),
          ],
        );
      },
    );
    controller.dispose();

    if (text == null || text.isEmpty || !mounted) return;
    final note = NoteItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: text,
      createdAt: DateTime.now(),
    );
    setState(() {
      _isSaving = true;
      _notes.insert(0, note);
    });
    try {
      await _saveNotes();
    } catch (error) {
      if (mounted) {
        setState(() => _notes.removeWhere((item) => item.id == note.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Eslatmani saqlab bo‘lmadi: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF8B78D6)),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B78D6).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(
                      Icons.sticky_note_2_rounded,
                      color: Color(0xFF8B78D6),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Eslatmalar',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          'Kichik fikrlar va xotiralar',
                          style: TextStyle(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.62,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filled(
                    onPressed: _isSaving ? null : _openComposer,
                    tooltip: 'Yangi eslatma qo‘shish',
                    icon: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (_notes.isEmpty)
                Expanded(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.note_add_rounded,
                            size: 48,
                            color: Color(0xFF8B78D6),
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Hali eslatma yo‘q',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Yuqoridagi + tugmasi bilan yangi eslatma yozing.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.62,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: _notes.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final note = _notes[index];
                      final formattedDate = DateFormat('dd.MM.yyyy, HH:mm')
                          .format(note.createdAt);

                      return Container(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.08,
                            ),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF8B78D6)
                                  .withValues(alpha: 0.08),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 16,
                                  color: Color(0xFF8B78D6),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  formattedDate,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.62),
                                  ),
                                ),
                                const Spacer(),
                                IconButton(
                                  onPressed: () => _deleteNote(index),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.62),
                                  ),
                                  tooltip: 'O‘chirish',
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              note.text,
                              style: TextStyle(
                                color: theme.colorScheme.onSurface,
                                fontSize: 15,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
