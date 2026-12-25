import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/localization.dart';
import 'pairing_screen.dart';
import 'core/responsive_layout.dart';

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
  const NotesScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final List<NoteItem> _notes = [];
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isDiaryLoading = true;
  bool _isDiarySaving = false;
  bool _showSharedDiary = true;
  String? _coupleId;
  String? _diaryError;
  List<Map<String, dynamic>> _diaryEntries = [];
  RealtimeChannel? _diaryChannel;

  SupabaseClient get _supabase => Supabase.instance.client;

  String get _storageKey =>
      'together_notes_v1_${Supabase.instance.client.auth.currentUser?.id ?? 'guest'}';

  StreamSubscription? _authSubscription;

  @override
  void initState() {
    super.initState();
    _loadNotes();
    _loadSharedDiary();
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (mounted) _loadNotes();
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _diaryChannel?.unsubscribe();
    super.dispose();
  }

  Future<void> _loadSharedDiary() async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _isDiaryLoading = false);
      return;
    }

    try {
      final pairing = await _supabase.rpc('get_my_pairing_info');
      final coupleId = pairing is Map && pairing['is_paired'] == true
          ? pairing['couple_id']?.toString()
          : null;
      if (!mounted) return;

      if (coupleId == null) {
        _diaryChannel?.unsubscribe();
        setState(() {
          _coupleId = null;
          _diaryEntries = [];
          _diaryError = null;
          _isDiaryLoading = false;
        });
        return;
      }

      final entries = await _supabase
          .from('shared_diary_entries')
          .select()
          .eq('couple_id', coupleId)
          .order('entry_date', ascending: false)
          .order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        _coupleId = coupleId;
        _diaryEntries = List<Map<String, dynamic>>.from(entries);
        _diaryError = null;
        _isDiaryLoading = false;
      });
      _subscribeToDiary(coupleId);
    } catch (error) {
      // Fallback: query couple_members directly for couple_id, then load shared_diary_entries
      try {
        final user = _supabase.auth.currentUser;
        if (user == null) {
          if (mounted) {
            setState(() {
              _diaryError = error.toString();
              _isDiaryLoading = false;
            });
          }
          return;
        }

        final membership = await _supabase
            .from('couple_members')
            .select('couple_id')
            .eq('user_id', user.id)
            .maybeSingle();

        final coupleId = membership?['couple_id']?.toString();
        if (coupleId == null) {
          if (mounted) {
            setState(() {
              _coupleId = null;
              _diaryEntries = [];
              _diaryError = null;
              _isDiaryLoading = false;
            });
          }
          return;
        }

        final entries = await _supabase
            .from('shared_diary_entries')
            .select()
            .eq('couple_id', coupleId)
            .order('entry_date', ascending: false)
            .order('created_at', ascending: false);

        if (!mounted) return;
        setState(() {
          _coupleId = coupleId;
          _diaryEntries = List<Map<String, dynamic>>.from(entries);
          _diaryError = null;
          _isDiaryLoading = false;
        });
        _subscribeToDiary(coupleId);
      } catch (fallbackError) {
        if (!mounted) return;
        setState(() {
          _diaryError = fallbackError.toString();
          _isDiaryLoading = false;
        });
      }
    }
  }

  void _subscribeToDiary(String coupleId) {
    _diaryChannel?.unsubscribe();
    _diaryChannel = _supabase.channel('shared_diary_$coupleId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'shared_diary_entries',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'couple_id',
          value: coupleId,
        ),
        callback: (payload) {
          if (!mounted) return;
          setState(() {
            if (payload.eventType == PostgresChangeEvent.insert) {
              final entry = payload.newRecord;
              if (!_diaryEntries.any((item) => item['id'] == entry['id'])) {
                _diaryEntries.insert(0, entry);
              }
            } else if (payload.eventType == PostgresChangeEvent.update) {
              final entry = payload.newRecord;
              final index = _diaryEntries.indexWhere(
                (item) => item['id'] == entry['id'],
              );
              if (index >= 0) _diaryEntries[index] = entry;
            } else if (payload.eventType == PostgresChangeEvent.delete) {
              final deletedId = payload.oldRecord['id'];
              _diaryEntries.removeWhere((item) => item['id'] == deletedId);
            }
          });
        },
      )
      ..subscribe();
  }

  Future<void> _openDiaryComposer({Map<String, dynamic>? entry}) async {
    if (_coupleId == null) {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const PairingScreen()));
      await _loadSharedDiary();
      return;
    }

    final titleController = TextEditingController(
      text: entry?['title']?.toString() ?? '',
    );
    final bodyController = TextEditingController(
      text: entry?['body']?.toString() ?? '',
    );
    final formKey = GlobalKey<FormState>();
    final values = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          entry == null
              ? tr(context, uz: 'Kundalik yozuvi', en: 'Diary entry')
              : tr(context, uz: 'Yozuvni tahrirlash', en: 'Edit entry'),
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: titleController,
                maxLength: 160,
                decoration: InputDecoration(
                  labelText: tr(context, uz: 'Sarlavha', en: 'Title'),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: bodyController,
                maxLines: 5,
                minLines: 3,
                maxLength: 12000,
                decoration: InputDecoration(
                  labelText: tr(context, uz: 'Yozuv', en: 'Entry'),
                  hintText: tr(
                    context,
                    uz: 'Birgalikdagi kuningiz haqida yozing...',
                    en: 'Write about your day together...',
                  ),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? tr(
                        context,
                        uz: 'Yozuv matnini kiriting.',
                        en: 'Enter the diary text.',
                      )
                    : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(tr(context, uz: 'Bekor qilish', en: 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() == true) {
                Navigator.of(dialogContext).pop([
                  titleController.text.trim(),
                  bodyController.text.trim(),
                ]);
              }
            },
            child: Text(
              tr(
                context,
                uz: entry == null ? 'Saqlash' : 'Yangilash',
                en: entry == null ? 'Save' : 'Update',
              ),
            ),
          ),
        ],
      ),
    );
    titleController.dispose();
    bodyController.dispose();

    if (values == null || !mounted || _coupleId == null) return;
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    setState(() => _isDiarySaving = true);
    try {
      if (entry == null) {
        await _supabase.from('shared_diary_entries').insert({
          'couple_id': _coupleId,
          'author_id': user.id,
          'title': values[0],
          'body': values[1],
          'entry_date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
        });
      } else {
        await _supabase
            .from('shared_diary_entries')
            .update({'title': values[0], 'body': values[1]})
            .eq('id', entry['id'].toString())
            .eq('author_id', user.id);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Kundalikka yozib bo‘lmadi: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isDiarySaving = false);
    }
  }

  Future<void> _deleteDiaryEntry(String entryId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(context, uz: 'Yozuvni o‘chirish', en: 'Delete entry')),
        content: Text(
          tr(
            context,
            uz: 'Bu kundalik yozuvini o‘chirmoqchimisiz?',
            en: 'Do you want to delete this diary entry?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(tr(context, uz: 'Bekor qilish', en: 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(tr(context, uz: 'O‘chirish', en: 'Delete')),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final user = _supabase.auth.currentUser;
    if (user == null) return;
    try {
      await _supabase
          .from('shared_diary_entries')
          .delete()
          .eq('id', entryId)
          .eq('author_id', user.id);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Kundalik yozuvini o‘chirib bo‘lmadi: $error'),
          ),
        );
      }
    }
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
          title: Text(tr(context, uz: 'Yangi eslatma', en: 'New note')),
          content: TextField(
            controller: controller,
            maxLines: 5,
            minLines: 3,
            decoration: InputDecoration(
              hintText: tr(
                context,
                uz: 'O‘ylaganingizni yozing...',
                en: 'Write down your thoughts...',
              ),
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(tr(context, uz: 'Bekor qilish', en: 'Cancel')),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: Text(tr(context, uz: 'Saqlash', en: 'Save')),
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
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxContentWidth(context)),
            child: Padding(
              padding: EdgeInsets.fromLTRB(context.responsivePadding, context.responsivePadding, context.responsivePadding, context.responsivePadding * 2),
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: widget.onBack ?? () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                    tooltip: tr(context, uz: 'Orqaga', en: 'Back'),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    padding: EdgeInsets.all(context.responsivePadding*0.75),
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
                          _showSharedDiary
                              ? tr(
                                  context,
                                  uz: 'Birgalikdagi kundalik',
                                  en: 'Shared diary',
                                )
                              : tr(
                                  context,
                                  uz: 'Shaxsiy eslatmalar',
                                  en: 'Private notes',
                                ),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          _showSharedDiary
                              ? tr(
                                  context,
                                  uz: 'Faqat siz va juftingiz uchun',
                                  en: 'Only for you and your partner',
                                )
                              : tr(
                                  context,
                                  uz: 'Kichik fikrlar va xotiralar',
                                  en: 'Small thoughts and memories',
                                ),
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
                    onPressed: _showSharedDiary
                        ? (_isDiarySaving ? null : _openDiaryComposer)
                        : (_isSaving ? null : _openComposer),
                    tooltip: _showSharedDiary
                        ? tr(
                            context,
                            uz: 'Kundalikka yozish',
                            en: 'Write in diary',
                          )
                        : tr(
                            context,
                            uz: 'Yangi eslatma qo‘shish',
                            en: 'Add a note',
                          ),
                    icon: (_showSharedDiary ? _isDiarySaving : _isSaving)
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.menu_book_rounded),
                    label: Text(
                      tr(context, uz: 'Umumiy kundalik', en: 'Shared diary'),
                    ),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.sticky_note_2_outlined),
                    label: Text(tr(context, uz: 'Shaxsiy', en: 'Private')),
                  ),
                ],
                selected: {_showSharedDiary},
                onSelectionChanged: (selection) {
                  setState(() => _showSharedDiary = selection.single);
                },
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _showSharedDiary
                    ? _buildSharedDiaryContent(theme)
                    : _buildPrivateNotesContent(theme),
              ),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSharedDiaryContent(ThemeData theme) {
    if (_isDiaryLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF8B78D6)),
      );
    }
    if (_diaryError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 40),
            const SizedBox(height: 8),
            Text(
              tr(
                context,
                uz: 'Kundalikni yuklab bo‘lmadi',
                en: 'Could not load the diary',
              ),
            ),
            Text(_diaryError!, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                setState(() => _isDiaryLoading = true);
                _loadSharedDiary();
              },
              child: Text(tr(context, uz: 'Qayta urinish', en: 'Retry')),
            ),
          ],
        ),
      );
    }
    if (_coupleId == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.favorite_border_rounded,
              size: 44,
              color: Color(0xFF8B78D6),
            ),
            const SizedBox(height: 10),
            Text(
              tr(
                context,
                uz: 'Umumiy kundalik uchun juftingiz bilan bog‘laning.',
                en: 'Connect with your partner to use the shared diary.',
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _openDiaryComposer,
              icon: const Icon(Icons.link_rounded),
              label: Text(tr(context, uz: 'Juftlash', en: 'Connect')),
            ),
          ],
        ),
      );
    }
    if (_diaryEntries.isEmpty) {
      return _buildEmptyState(
        theme,
        icon: Icons.menu_book_rounded,
        title: tr(
          context,
          uz: 'Kundalik hozircha bo‘sh',
          en: 'Your diary is empty for now',
        ),
        subtitle: tr(
          context,
          uz: 'Birinchi umumiy xotirani + tugmasi bilan yozing.',
          en: 'Use the + button to write your first shared memory.',
        ),
      );
    }

    final userId = _supabase.auth.currentUser?.id;
    return ListView.separated(
      itemCount: _diaryEntries.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final entry = _diaryEntries[index];
        final id = entry['id'].toString();
        final authorId = entry['author_id']?.toString();
        final date = DateTime.tryParse(entry['entry_date']?.toString() ?? '');
        final dateText = date == null
            ? ''
            : DateFormat('dd.MM.yyyy').format(date);
        final title = entry['title']?.toString() ?? '';

        return Card(
          child: Padding(
            padding: EdgeInsets.all(context.responsivePadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_month_rounded,
                      size: 16,
                      color: Color(0xFF8B78D6),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      dateText,
                      style: TextStyle(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.65,
                        ),
                        fontSize: 12,
                      ),
                    ),
                    const Spacer(),
                    if (authorId == userId) ...[
                      IconButton(
                        tooltip: tr(context, uz: 'Tahrirlash', en: 'Edit'),
                        onPressed: () => _openDiaryComposer(entry: entry),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: tr(context, uz: 'O‘chirish', en: 'Delete'),
                        onPressed: () => _deleteDiaryEntry(id),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ],
                ),
                if (title.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  entry['body']?.toString() ?? '',
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPrivateNotesContent(ThemeData theme) {
    if (_notes.isEmpty) {
      return _buildEmptyState(
        theme,
        icon: Icons.note_add_rounded,
        title: 'Hali eslatma yo‘q',
        subtitle: 'Yuqoridagi + tugmasi bilan yangi eslatma yozing.',
      );
    }

    return ListView.separated(
      itemCount: _notes.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final note = _notes[index];
        final formattedDate = DateFormat('dd.MM.yyyy, HH:mm')
            .format(note.createdAt);

        return Card(
          child: Padding(
            padding: EdgeInsets.all(context.responsivePadding),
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
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.62,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => _deleteNote(index),
                      icon: const Icon(Icons.delete_outline_rounded),
                      tooltip: tr(context, uz: 'O‘chirish', en: 'Delete'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  note.text,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(
    ThemeData theme, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Container(
        padding: EdgeInsets.all(context.responsivePadding*1.5),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: const Color(0xFF8B78D6)),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
