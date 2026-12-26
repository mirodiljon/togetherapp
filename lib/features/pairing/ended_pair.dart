import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';

/// A pair both people agreed to end, which this person has not left yet.
/// Until they do, the server lets them into no new pair.
@immutable
class EndedPair {
  const EndedPair({required this.partnerLeft, required this.files});

  static EndedPair? fromAnswer(Object? answer) {
    if (answer is! Map) return null;
    final rows = answer['my_files'];
    return EndedPair(
      partnerLeft: answer['partner_left'] == true,
      files: [
        if (rows is List)
          for (final row in rows)
            if (row is Map)
              (bucket: '${row['bucket']}', name: '${row['name']}'),
      ],
    );
  }

  final bool partnerLeft;

  /// The photos and voice messages this person sent themselves.
  final List<({String bucket, String name})> files;
}

/// Null when there is none, and on a server that does not have this step yet.
Future<EndedPair?> loadEndedPair(SupabaseClient client) async {
  try {
    return EndedPair.fromAnswer(await client.rpc('get_my_ended_pair'));
  } on PostgrestException catch (error) {
    if (error.code == 'PGRST202' || error.code == '42883') return null;
    rethrow;
  }
}

/// Deletes this person's own files and lets them go. It can be asked again
/// after a lost connection: it carries on with what is left.
Future<void> leaveEndedPair(SupabaseClient client) async {
  final ended = await loadEndedPair(client);
  if (ended == null) return;
  final names = <String, List<String>>{};
  for (final file in ended.files) {
    (names[file.bucket] ??= []).add(file.name);
  }
  const atOnce = 100;
  for (final MapEntry(key: bucket, value: all) in names.entries) {
    for (var from = 0; from < all.length; from += atOnce) {
      await client.storage
          .from(bucket)
          .remove(all.skip(from).take(atOnce).toList());
    }
  }
  // The server refuses while one of the files is still there.
  await client.rpc('leave_ended_pair');
}

/// Says what will be gone, and leaves only on a clear yes. Returns true once
/// the person is free to pair again.
Future<bool> askToLeaveEndedPair(
  BuildContext context,
  EndedPair ended, {
  required Future<void> Function() onLeave,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _LeaveDialog(ended: ended, onLeave: onLeave),
    ) ??
    false;

class _LeaveDialog extends StatefulWidget {
  const _LeaveDialog({required this.ended, required this.onLeave});

  final EndedPair ended;
  final Future<void> Function() onLeave;

  @override
  State<_LeaveDialog> createState() => _LeaveDialogState();
}

class _LeaveDialogState extends State<_LeaveDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _leave() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onLeave();
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyError(context, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final count = widget.ended.files.length;
    final error = _error;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          tr(
            context,
            uz: 'Eski juftlikni yopasizmi?',
            en: 'Close the old pair?',
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                context,
                uz:
                    'Yangi juftlik shundan keyin ochiladi. Buni qaytarib '
                    'bo‘lmaydi.',
                en:
                    'You can start a new pair after that. This can’t be '
                    'undone.',
              ),
            ),
            if (count > 0) ...[
              const SizedBox(height: 12),
              Text(
                tr(
                  context,
                  uz:
                      'Siz yuborgan $count ta rasm va ovozli xabar butunlay '
                      'o‘chadi.',
                  en: count == 1
                      ? 'The 1 photo or voice message you sent is deleted for '
                            'good.'
                      : 'The $count photos and voice messages you sent are '
                            'deleted for good.',
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              widget.ended.partnerLeft
                  ? tr(
                      context,
                      uz:
                          'Juftingiz allaqachon yopgan. Shuning uchun suhbat, '
                          'xotiralar va kundalik ham hoziroq o‘chadi.',
                      en:
                          'Your partner has already closed it, so the chat, '
                          'memories and diary are deleted now too.',
                    )
                  : tr(
                      context,
                      uz:
                          'Suhbat, xotiralar va kundalik juftingiz ham '
                          'yopganda o‘chadi. Ungacha ular ikkovingizga ham '
                          'yopiq turadi.',
                      en:
                          'The chat, memories and diary are deleted when your '
                          'partner closes it too. Until then they stay closed '
                          'to both of you.',
                    ),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(error, style: TextStyle(color: colors.error)),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: Text(tr(context, uz: 'Hozircha qolsin', en: 'Not now')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: _busy ? null : _leave,
            child: _busy
                ? SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: tr(
                        context,
                        uz: 'Yopilmoqda',
                        en: 'Closing',
                      ),
                    ),
                  )
                : Text(tr(context, uz: 'Yopish', en: 'Close it')),
          ),
        ],
      ),
    );
  }
}
