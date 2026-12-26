import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';

enum _Choice { request, approve, decline, cancel }

/// Ending a pair takes both people: one asks, the other agrees separately.
/// Returns true when the pair has just ended.
Future<bool> managePairDisconnect(
  BuildContext context,
  SupabaseClient client, {
  required String? partnerName,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  try {
    final result = await client.rpc('get_pair_disconnect_status');
    if (!context.mounted) return false;
    final status = result is Map ? result : const <String, dynamic>{};
    final choice = await showDialog<_Choice>(
      context: context,
      builder: (context) => _DisconnectDialog(
        requestedByMe: status['requested_by_me'] == true,
        requestedByPartner: status['requested_by_partner'] == true,
        partnerName:
            partnerName ?? tr(context, uz: 'Juftingiz', en: 'Your partner'),
      ),
    );
    if (choice == null || !context.mounted) return false;

    switch (choice) {
      case _Choice.decline:
        await client.rpc('decline_pair_disconnect_request');
        if (context.mounted) {
          say(tr(context, uz: 'So‘rov rad etildi.', en: 'Request declined.'));
        }
        return false;
      case _Choice.cancel:
        await client.rpc('cancel_pair_disconnect_request');
        if (context.mounted) {
          say(
            tr(
              context,
              uz: 'So‘rovingiz bekor qilindi.',
              en: 'Your request was cancelled.',
            ),
          );
        }
        return false;
      case _Choice.request:
      case _Choice.approve:
        final ended = await client.rpc('request_pair_disconnect') == true;
        if (context.mounted) {
          say(
            ended
                ? tr(
                    context,
                    uz: 'Juftlik ikkovingizning roziligingiz bilan uzildi.',
                    en: 'The pair has ended with both of you agreeing.',
                  )
                : tr(
                    context,
                    uz: 'So‘rov yuborildi. Juftingiz ham rozi bo‘lishi kerak.',
                    en: 'Request sent. Your partner has to agree too.',
                  ),
          );
        }
        return ended;
    }
  } catch (error) {
    if (context.mounted) say(friendlyError(context, error));
    return false;
  }
}

class _DisconnectDialog extends StatelessWidget {
  const _DisconnectDialog({
    required this.requestedByMe,
    required this.requestedByPartner,
    required this.partnerName,
  });

  final bool requestedByMe;
  final bool requestedByPartner;
  final String partnerName;

  @override
  Widget build(BuildContext context) {
    final danger = FilledButton.styleFrom(
      backgroundColor: Theme.of(context).colorScheme.error,
      foregroundColor: Theme.of(context).colorScheme.onError,
    );
    final consequence = tr(
      context,
      uz:
          'Uzilgach, suhbat, xotiralar va kundalik ikkovingiz uchun ham '
          'yopiladi. Kerakli rasm va yozuvlarni oldin saqlab oling.',
      en:
          'Once it ends, the chat, memories and diary close for both of you. '
          'Save the photos and notes you want to keep first.',
    );

    if (requestedByPartner) {
      return AlertDialog(
        title: Text(
          tr(
            context,
            uz: '$partnerName juftlikni uzmoqchi',
            en: '$partnerName wants to end the pair',
          ),
        ),
        content: Text(
          '${tr(context, uz: 'Faqat siz ham rozi bo‘lsangiz uziladi.', en: 'It ends only if you agree too.')} $consequence',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, _Choice.decline),
            child: Text(tr(context, uz: 'Rad etish', en: 'Decline')),
          ),
          FilledButton(
            style: danger,
            onPressed: () => Navigator.pop(context, _Choice.approve),
            child: Text(tr(context, uz: 'Men ham roziman', en: 'I agree')),
          ),
        ],
      );
    }
    if (requestedByMe) {
      return AlertDialog(
        title: Text(
          tr(context, uz: 'Javob kutilmoqda', en: 'Waiting for an answer'),
        ),
        content: Text(
          tr(
            context,
            uz:
                '$partnerName hali rozi bo‘lmadi. So‘rovni qaytarib '
                'olishingiz mumkin.',
            en:
                '$partnerName hasn’t agreed yet. You can take your request '
                'back.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr(context, uz: 'Yopish', en: 'Close')),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, _Choice.cancel),
            child: Text(
              tr(context, uz: 'So‘rovni qaytarish', en: 'Take it back'),
            ),
          ),
        ],
      );
    }
    return AlertDialog(
      title: Text(tr(context, uz: 'Juftlikni uzasizmi?', en: 'End the pair?')),
      content: Text(
        '${tr(context, uz: '$partnerName so‘rovingizni ko‘radi va alohida rozi bo‘lishi kerak.', en: '$partnerName will see your request and has to agree separately.')} $consequence',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr(context, uz: 'Yo‘q', en: 'No')),
        ),
        FilledButton(
          style: danger,
          onPressed: () => Navigator.pop(context, _Choice.request),
          child: Text(tr(context, uz: 'So‘rov yuborish', en: 'Send request')),
        ),
      ],
    );
  }
}
