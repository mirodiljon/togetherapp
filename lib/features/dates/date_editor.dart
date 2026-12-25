import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_text_field.dart';
import 'dates_screen.dart';
import 'important_date.dart';

/// Adds a date, or changes [date].
class DateEditorScreen extends StatefulWidget {
  const DateEditorScreen({super.key, required this.controller, this.date});

  final DatesController controller;
  final ImportantDate? date;

  @override
  State<DateEditorScreen> createState() => _DateEditorScreenState();
}

class _DateEditorScreenState extends State<DateEditorScreen> {
  late final _title = TextEditingController(text: widget.date?.title ?? '');
  late DateKind _kind = widget.date?.kind ?? DateKind.birthday;
  late DateTime? _date = widget.date?.date;
  late bool _repeats = widget.date?.repeats ?? true;
  bool _busy = false;

  bool get _canSave => !_busy && _title.text.trim().isNotEmpty && _date != null;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      // A birthday is quicker to find when the year comes first.
      initialDatePickerMode: _kind == DateKind.birthday && _date == null
          ? DatePickerMode.year
          : DatePickerMode.day,
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await action();
      if (mounted) navigator.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(friendlyError(context, error))));
    }
  }

  Future<void> _delete() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          tr(dialog, uz: 'Sana o‘chirilsinmi?', en: 'Delete this date?'),
        ),
        content: Text(
          tr(
            dialog,
            uz: 'U juftingizda ham o‘chadi.',
            en: 'It goes from your partner’s phone too.',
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
    if (sure == true && mounted) {
      await _run(() => widget.controller.delete(widget.date!.id));
    }
  }

  String _kindName(DateKind kind) => switch (kind) {
    DateKind.birthday => tr(context, uz: 'Tug‘ilgan kun', en: 'Birthday'),
    DateKind.anniversary => tr(context, uz: 'Yillik', en: 'Anniversary'),
    DateKind.other => tr(context, uz: 'Boshqa', en: 'Other'),
  };

  @override
  Widget build(BuildContext context) {
    final date = _date;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.date == null
              ? tr(context, uz: 'Yangi sana', en: 'New date')
              : tr(context, uz: 'Sanani tahrirlash', en: 'Edit the date'),
        ),
        actions: [
          if (widget.date != null)
            IconButton(
              tooltip: tr(context, uz: 'O‘chirish', en: 'Delete'),
              onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final kind in DateKind.values)
                      ChoiceChip(
                        avatar: Icon(dateIcon(kind), size: 18),
                        showCheckmark: false,
                        label: Text(_kindName(kind)),
                        selected: _kind == kind,
                        onSelected: _busy
                            ? null
                            : (_) => setState(() => _kind = kind),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                GlassTextField(
                  controller: _title,
                  enabled: !_busy,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.sentences,
                  label: tr(context, uz: 'Nomi', en: 'Name'),
                  hint: switch (_kind) {
                    DateKind.birthday => tr(
                      context,
                      uz: 'Masalan, oyimning tug‘ilgan kuni',
                      en: 'For example, Mom’s birthday',
                    ),
                    DateKind.anniversary => tr(
                      context,
                      uz: 'Masalan, tanishgan kunimiz',
                      en: 'For example, the day we met',
                    ),
                    DateKind.other => tr(
                      context,
                      uz: 'Masalan, sayohat',
                      en: 'For example, our trip',
                    ),
                  },
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_month_rounded),
                  title: Text(tr(context, uz: 'Kuni', en: 'Day')),
                  subtitle: Text(
                    date == null
                        ? tr(context, uz: 'Tanlang', en: 'Choose')
                        : DateFormat('dd.MM.yyyy').format(date),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _busy ? null : _pick,
                ),
                if (_kind == DateKind.other)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.repeat_rounded),
                    title: Text(tr(context, uz: 'Har yili', en: 'Every year')),
                    value: _repeats,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _repeats = value),
                  ),
                const SizedBox(height: 20),
                GlassButton(
                  expanded: true,
                  isLoading: _busy,
                  onPressed: _canSave
                      ? () => _run(
                          () => widget.controller.save(
                            ImportantDate.values(
                              title: _title.text.trim(),
                              kind: _kind,
                              date: date!,
                              // Only the other days can be there just once.
                              repeats: _kind != DateKind.other || _repeats,
                            ),
                            id: widget.date?.id,
                          ),
                        )
                      : null,
                  child: Text(tr(context, uz: 'Saqlash', en: 'Save')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
