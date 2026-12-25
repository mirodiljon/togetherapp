import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import 'diary_controller.dart';

/// A full page for writing. The text stays on screen until it is stored, so a
/// lost connection never loses what was written.
class EntryEditorScreen extends StatefulWidget {
  const EntryEditorScreen({
    super.key,
    required this.heading,
    required this.hint,
    required this.onSave,
    this.initial,
    this.isDiary = true,
  });

  final String heading;
  final String hint;
  final DiaryDraft? initial;

  /// A diary entry has a title and a day, a private note is only text.
  final bool isDiary;
  final Future<void> Function(DiaryDraft draft) onSave;

  @override
  State<EntryEditorScreen> createState() => _EntryEditorScreenState();
}

class _EntryEditorScreenState extends State<EntryEditorScreen> {
  late final _title = TextEditingController(text: widget.initial?.title ?? '');
  late final _body = TextEditingController(text: widget.initial?.body ?? '');
  late DateTime _date = widget.initial?.date ?? DateTime.now();
  bool _saving = false;

  bool get _changed =>
      _title.text.trim() != (widget.initial?.title.trim() ?? '') ||
      _body.text.trim() != (widget.initial?.body.trim() ?? '') ||
      (widget.initial != null && _date != widget.initial!.date);

  bool get _canSave => _body.text.trim().isNotEmpty && _changed && !_saving;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(now) ? now : _date,
      firstDate: DateTime(1970),
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    try {
      await widget.onSave(
        DiaryDraft(
          title: _title.text.trim(),
          body: _body.text.trim(),
          date: _date,
        ),
      );
      if (mounted) navigator.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(friendlyError(context, error))));
    }
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          tr(
            dialog,
            uz: 'Yozganingiz saqlanmasinmi?',
            en: 'Leave without saving?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(tr(dialog, uz: 'Yozishda davom etish', en: 'Stay')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(tr(dialog, uz: 'Saqlamay chiqish', en: 'Leave')),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const plain = InputDecoration(
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      filled: false,
      counterText: '',
      contentPadding: EdgeInsets.zero,
    );
    return PopScope(
      canPop: _saving || !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.heading),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _saving
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : TextButton(
                      onPressed: _canSave ? _save : null,
                      child: Text(tr(context, uz: 'Saqlash', en: 'Save')),
                    ),
            ),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  if (widget.isDiary) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        avatar: const Icon(
                          Icons.calendar_month_rounded,
                          size: 18,
                        ),
                        label: Text(DateFormat('dd.MM.yyyy').format(_date)),
                        tooltip: tr(
                          context,
                          uz: 'Kunni o‘zgartirish',
                          en: 'Change the day',
                        ),
                        onPressed: _saving ? null : _pickDate,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _title,
                      enabled: !_saving,
                      maxLength: 160,
                      maxLines: null,
                      textInputAction: TextInputAction.next,
                      textCapitalization: TextCapitalization.sentences,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: plain.copyWith(
                        hintText: tr(
                          context,
                          uz: 'Sarlavha (ixtiyoriy)',
                          en: 'Title (optional)',
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _body,
                    enabled: !_saving,
                    autofocus: widget.initial == null,
                    maxLength: 12000,
                    maxLines: null,
                    minLines: 8,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                    decoration: plain.copyWith(hintText: widget.hint),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
