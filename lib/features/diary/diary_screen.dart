import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/glass_card.dart';
import 'diary_controller.dart';
import 'entry_editor.dart';
import 'private_notes.dart';

enum DiaryTab { shared, private }

/// The shared diary, and next to it the notes only this person sees.
class NotesScreen extends StatefulWidget {
  const NotesScreen({
    super.key,
    required this.client,
    required this.coupleId,
    required this.userId,
    required this.partnerName,
    required this.tab,
    required this.tabRequest,
    required this.onTabChanged,
    required this.onPair,
    this.pairEnded = false,
    this.diaryApi,
  });

  final SupabaseClient client;

  /// Null while there is no partner. The private notes work without one.
  final String? coupleId;
  final String userId;
  final String partnerName;
  final DiaryTab tab;

  /// Goes up each time another page asks for [tab].
  final int tabRequest;
  final ValueChanged<DiaryTab> onTabChanged;
  final VoidCallback onPair;
  final bool pairEnded;

  /// Replaced in tests.
  final DiaryApi? diaryApi;

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  late DiaryTab _tab = widget.tab;
  late final PrivateNotesController _notes = PrivateNotesController(
    widget.userId,
  );
  DiaryController? _diary;
  late final AppLifecycleListener _lifecycle;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _openDiary();
    unawaited(_notes.load());
    // Changes made while the phone slept do not arrive by themselves.
    _lifecycle = AppLifecycleListener(onResume: () => _diary?.reload());
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) _diary?.loadMore();
    });
  }

  void _openDiary() {
    final coupleId = widget.coupleId;
    if (coupleId == null) return;
    _diary = DiaryController(
      widget.diaryApi ??
          SupabaseDiaryApi(
            widget.client,
            coupleId: coupleId,
            userId: widget.userId,
          ),
    )..start();
  }

  @override
  void didUpdateWidget(NotesScreen old) {
    super.didUpdateWidget(old);
    if (widget.tabRequest != old.tabRequest) _tab = widget.tab;
    if (widget.coupleId != old.coupleId) {
      _diary?.dispose();
      _diary = null;
      _openDiary();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _scroll.dispose();
    _diary?.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _push(Widget page) {
    return Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
  }

  void _writeDiary([DiaryEntry? entry]) {
    final diary = _diary;
    if (diary == null) {
      widget.onPair();
      return;
    }
    _push(
      EntryEditorScreen(
        heading: entry == null
            ? tr(context, uz: 'Yangi yozuv', en: 'New entry')
            : tr(context, uz: 'Yozuvni tahrirlash', en: 'Edit entry'),
        hint: tr(
          context,
          uz: 'Kuningiz qanday o‘tdi?',
          en: 'How was your day?',
        ),
        initial: entry == null
            ? null
            : DiaryDraft(
                title: entry.title,
                body: entry.body,
                date: entry.date,
              ),
        onSave: (draft) => diary.save(draft, id: entry?.id),
      ),
    );
  }

  void _writeNote([NoteItem? note]) {
    _push(
      EntryEditorScreen(
        heading: note == null
            ? tr(context, uz: 'Yangi qayd', en: 'New note')
            : tr(context, uz: 'Qaydni tahrirlash', en: 'Edit note'),
        hint: tr(
          context,
          uz: 'O‘ylaganingizni yozing',
          en: 'Write down your thoughts',
        ),
        isDiary: false,
        initial: note == null
            ? null
            : DiaryDraft(title: '', body: note.text, date: note.createdAt),
        onSave: (draft) => _notes.save(draft.body, id: note?.id),
      ),
    );
  }

  Future<bool> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          tr(dialog, uz: 'Yozuv o‘chirilsinmi?', en: 'Delete this entry?'),
        ),
        content: Text(
          tr(
            dialog,
            uz: 'Uni qaytarib bo‘lmaydi.',
            en: 'It cannot be brought back.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(tr(dialog, uz: 'Bekor qilish', en: 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialog).colorScheme.error,
            ),
            child: Text(tr(dialog, uz: 'O‘chirish', en: 'Delete')),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _delete(Future<void> Function() action) async {
    if (!await _confirmDelete()) return;
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(friendlyError(context, error))));
    }
  }

  String _author(DiaryEntry entry) => entry.authorId == widget.userId
      ? tr(context, uz: 'Siz', en: 'You')
      : widget.partnerName;

  @override
  Widget build(BuildContext context) {
    final shared = _tab == DiaryTab.shared;
    final canWrite = !shared || widget.coupleId != null;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              heroTag: 'diary-write',
              onPressed: shared ? _writeDiary : _writeNote,
              icon: const Icon(Icons.edit_rounded),
              label: Text(tr(context, uz: 'Yozish', en: 'Write')),
            )
          : null,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<DiaryTab>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: DiaryTab.shared,
                          icon: const Icon(Icons.menu_book_rounded),
                          label: Text(tr(context, uz: 'Umumiy', en: 'Shared')),
                        ),
                        ButtonSegment(
                          value: DiaryTab.private,
                          icon: const Icon(Icons.lock_outline_rounded),
                          label: Text(
                            tr(context, uz: 'Shaxsiy', en: 'Private'),
                          ),
                        ),
                      ],
                      selected: {_tab},
                      onSelectionChanged: (choice) {
                        setState(() => _tab = choice.single);
                        widget.onTabChanged(_tab);
                      },
                    ),
                  ),
                ),
                Expanded(child: shared ? _shared() : _private()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _shared() {
    final diary = _diary;
    if (diary == null) {
      return _Scrollable(
        child: UnpairedEmptyState(
          onPair: widget.onPair,
          pairEnded: widget.pairEnded,
        ),
      );
    }
    return ListenableBuilder(
      listenable: diary,
      builder: (context, _) {
        final entries = diary.entries;
        final Widget list;
        if (entries.isEmpty && diary.error != null) {
          list = _Scrollable(
            child: EmptyStateWidget(
              icon: const Icon(Icons.cloud_off_rounded),
              title: tr(
                context,
                uz: 'Kundalik ochilmadi',
                en: 'The diary did not open',
              ),
              subtitle: friendlyError(context, diary.error!),
              actionLabel: tr(context, uz: 'Qayta urinish', en: 'Try again'),
              onAction: diary.reload,
            ),
          );
        } else if (diary.isFirstLoad) {
          return const Center(child: CircularProgressIndicator());
        } else if (entries.isEmpty) {
          list = _Scrollable(
            child: EmptyStateWidget(
              icon: const Icon(Icons.menu_book_rounded),
              title: tr(
                context,
                uz: 'Kundalik hozircha bo‘sh',
                en: 'The diary is empty for now',
              ),
              subtitle: tr(
                context,
                uz:
                    'Birinchi yozuvni siz qoldiring. Uni ikkovingiz ham '
                    'o‘qiysiz.',
                en: 'Write the first entry. Both of you can read it.',
              ),
              actionLabel: tr(context, uz: 'Yozish', en: 'Write'),
              onAction: _writeDiary,
            ),
          );
        } else {
          list = ListView.separated(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: _listPadding(context, top: 4),
            itemCount: entries.length + (diary.hasMore ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              if (index == entries.length) {
                return const Center(child: CircularProgressIndicator());
              }
              final entry = entries[index];
              final own = entry.authorId == widget.userId;
              return _EntryCard(
                key: ValueKey(entry.id),
                title: entry.title,
                body: entry.body,
                meta:
                    '${_author(entry)} · '
                    '${DateFormat('dd.MM.yyyy').format(entry.date)}',
                own: own,
                onOpen: () => _push(
                  _EntryPage(
                    title: entry.title,
                    body: entry.body,
                    meta:
                        '${_author(entry)} · '
                        '${DateFormat('dd.MM.yyyy').format(entry.date)}',
                  ),
                ),
                onEdit: own ? () => _writeDiary(entry) : null,
                onDelete: own
                    ? () => _delete(() => diary.delete(entry.id))
                    : null,
              );
            },
          );
        }
        return RefreshIndicator(onRefresh: diary.reload, child: list);
      },
    );
  }

  Widget _private() {
    return ListenableBuilder(
      listenable: _notes,
      builder: (context, _) {
        if (!_notes.isLoaded) {
          return const Center(child: CircularProgressIndicator());
        }
        final notes = _notes.notes;
        if (notes.isEmpty) {
          final failed = _notes.error != null;
          return _Scrollable(
            child: EmptyStateWidget(
              icon: const Icon(Icons.lock_outline_rounded),
              title: failed
                  ? tr(
                      context,
                      uz: 'Qaydlar ochilmadi',
                      en: 'The notes did not open',
                    )
                  : tr(context, uz: 'Hali qayd yo‘q', en: 'No notes yet'),
              subtitle: tr(
                context,
                uz:
                    'Qaydlar faqat shu telefonda turadi, juftingiz ularni '
                    'ko‘rmaydi. Ilova o‘chirilsa, ular ham o‘chadi.',
                en:
                    'Notes stay on this phone only and your partner does not '
                    'see them. They go when the app is removed.',
              ),
              actionLabel: failed
                  ? tr(context, uz: 'Qayta urinish', en: 'Try again')
                  : tr(context, uz: 'Yozish', en: 'Write'),
              onAction: failed ? _notes.load : _writeNote,
            ),
          );
        }
        return ListView.separated(
          padding: _listPadding(context, top: 4),
          itemCount: notes.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final note = notes[index];
            final when = DateFormat('dd.MM.yyyy, HH:mm').format(note.createdAt);
            return _EntryCard(
              key: ValueKey(note.id),
              title: '',
              body: note.text,
              meta: when,
              own: true,
              onOpen: () =>
                  _push(_EntryPage(title: '', body: note.text, meta: when)),
              onEdit: () => _writeNote(note),
              onDelete: () => _delete(() => _notes.delete(note.id)),
            );
          },
        );
      },
    );
  }
}

/// Room for the write button at the end, above whatever covers the page there.
EdgeInsets _listPadding(BuildContext context, {required double top}) =>
    EdgeInsets.fromLTRB(16, top, 16, 96 + MediaQuery.paddingOf(context).bottom);

/// Lets an empty page be pulled down, and scrolls it on small screens.
class _Scrollable extends StatelessWidget {
  const _Scrollable({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: _listPadding(context, top: 24),
      children: [child],
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    super.key,
    required this.title,
    required this.body,
    required this.meta,
    required this.own,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final String title;
  final String body;
  final String meta;
  final bool own;
  final VoidCallback onOpen;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassCard(
      onTap: onOpen,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 40,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 4,
                  backgroundColor: own
                      ? TogetherColors.primary
                      : TogetherColors.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (onEdit != null || onDelete != null)
                  PopupMenuButton<VoidCallback>(
                    tooltip: tr(context, uz: 'Amallar', en: 'Actions'),
                    onSelected: (action) => action(),
                    itemBuilder: (menu) => [
                      if (onEdit != null)
                        PopupMenuItem(
                          value: onEdit,
                          child: Text(tr(menu, uz: 'Tahrirlash', en: 'Edit')),
                        ),
                      if (onDelete != null)
                        PopupMenuItem(
                          value: onDelete,
                          child: Text(tr(menu, uz: 'O‘chirish', en: 'Delete')),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 6),
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              body,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

/// The whole text of one entry.
class _EntryPage extends StatelessWidget {
  const _EntryPage({
    required this.title,
    required this.body,
    required this.meta,
  });

  final String title;
  final String body;
  final String meta;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(meta, style: theme.textTheme.titleMedium)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                if (title.isNotEmpty) ...[
                  Text(
                    title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                SelectableText(
                  body,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.6),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
