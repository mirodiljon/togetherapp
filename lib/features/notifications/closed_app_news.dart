import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/localization.dart';
import '../../core/phone.dart';
import '../../core/supabase_config.dart';
import '../dates/important_date.dart';
import 'app_notifications_controller.dart';

/// What a phone should tell about while the app is closed.
@immutable
class ClosedNewsPlan {
  const ClosedNewsPlan({
    required this.userId,
    required this.kinds,
    required this.languageCode,
    this.dates = const [],
  });

  final String userId;
  final Set<AppNotificationKind> kinds;
  final String languageCode;
  final List<ImportantDate> dates;
}

abstract interface class ClosedNewsApi {
  /// Returns the key this phone asks with from now on.
  Future<String> register(List<String> kinds, String? key);
  Future<void> remove(String key);
}

/// Keeps Android informed about what to look for while the app is closed.
///
/// Android itself does the looking, in `ClosedAppNews.kt`. It gets a key that
/// opens only a count per kind, the words to show, and the dates to remind of.
class ClosedAppNews {
  ClosedAppNews(this._api);

  static const _keyName = 'notification_key';

  final ClosedNewsApi _api;
  Future<void> _work = Future.value();
  String? _registeredFor;
  String? _lastPlan;
  bool _isOff = false;

  /// Follows a new plan. Null switches everything off.
  Future<void> update(ClosedNewsPlan? plan) {
    // One after another, so a quick off and on can't end the wrong way round.
    return _work = _work.then((_) => _apply(plan)).catchError((Object error) {
      if (kDebugMode) debugPrint('Closed app news: $error');
    });
  }

  Future<void> _apply(ClosedNewsPlan? plan) async {
    if (plan == null && _isOff) return;
    _isOff = plan == null;
    final prefs = await SharedPreferences.getInstance();
    var key = prefs.getString(_keyName);
    if (plan == null) {
      _registeredFor = null;
      _lastPlan = null;
      await forgetPhone();
      if (key != null) {
        await _api.remove(key).timeout(const Duration(seconds: 5));
      }
      return;
    }

    final kinds = [for (final kind in plan.kinds) kind.name]..sort();
    final wanted = '${plan.userId} $kinds';
    if (_registeredFor != wanted) {
      try {
        key = await _api.register(kinds, key);
        await prefs.setString(_keyName, key);
        _registeredFor = wanted;
      } catch (error) {
        // Without a network the reminders still work, and the rest is tried
        // again the next time the app comes to the front.
        if (kDebugMode) debugPrint('Closed app news: $error');
      }
    }
    final json = jsonEncode(
      closedNewsJson(plan, key: key, now: DateTime.now()),
    );
    if (json == _lastPlan) return;
    _lastPlan = json;
    await Phone.startClosedAppNews(json);
  }

  /// Also for a sign-out that the server ended: this part needs no session.
  static Future<void> forgetPhone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyName);
    await Phone.stopClosedAppNews();
  }
}

/// The plan in the form `ClosedAppNews.kt` reads.
@visibleForTesting
Map<String, Object?> closedNewsJson(
  ClosedNewsPlan plan, {
  required String? key,
  required DateTime now,
}) {
  String t({required String uz, required String en}) =>
      trForLanguage(plan.languageCode, uz: uz, en: en);
  Map<String, String> words(String one, [String? many]) => {
    'one': one,
    'many': many ?? one,
  };

  return {
    'title': 'Together',
    'check': key == null
        ? null
        : {
            'url': '$supabaseUrl/rest/v1/rpc/check_notifications',
            'apikey': supabaseKey,
            'key': key,
          },
    'channels': {
      'news': t(uz: 'Xabar va yangiliklar', en: 'Messages and news'),
      'thinking': t(uz: 'Seni o‘yladim', en: 'Thinking of you'),
      'dates': t(uz: 'Muhim sanalar', en: 'Our dates'),
    },
    // No names and nothing from the text itself: a lock screen has other
    // readers too.
    'texts': {
      'message': words(
        t(uz: 'Yangi xabar bor', en: 'You have a new message'),
        t(uz: '{n} ta yangi xabar bor', en: 'You have {n} new messages'),
      ),
      'diary': words(
        t(uz: 'Kundalikda yangi yozuv bor', en: 'New in your shared diary'),
      ),
      'question': words(
        t(
          uz: 'Juftingiz kun savoliga javob yozdi',
          en: 'Your partner answered today’s question',
        ),
      ),
      'date': words(
        t(uz: 'Yangi muhim sana qo‘shildi', en: 'A new date was added'),
      ),
      'thinking': words(
        t(uz: 'Juftingiz sizni o‘yladi', en: 'Your partner thought of you'),
      ),
      'wish': words(
        t(uz: 'Orzular ro‘yxatida yangilik bor', en: 'New on your wish list'),
      ),
    },
    'reminders': [
      for (final date in plan.dates)
        ..._reminders(date, now, plan.languageCode),
    ],
  };
}

/// At nine in the morning: on the day itself and the day before it.
Iterable<Map<String, Object?>> _reminders(
  ImportantDate date,
  DateTime now,
  String languageCode,
) sync* {
  final day = date.next(now);
  if (day == null) return;
  final texts = {
    1: trForLanguage(languageCode, uz: 'Ertaga', en: 'Tomorrow'),
    0: trForLanguage(languageCode, uz: 'Bugun', en: 'Today'),
  };
  for (final MapEntry(key: before, value: text) in texts.entries) {
    final at = DateTime(day.year, day.month, day.day - before, 9);
    final until = DateTime(day.year, day.month, day.day - before + 1);
    if (!until.isAfter(now)) continue;
    yield {
      'id': '${date.id}-$before',
      'at': at.millisecondsSinceEpoch,
      'until': until.millisecondsSinceEpoch,
      'title': date.title,
      'text': text,
    };
  }
}

class SupabaseClosedNewsApi implements ClosedNewsApi {
  const SupabaseClosedNewsApi(this._client);

  final SupabaseClient _client;

  @override
  Future<String> register(List<String> kinds, String? key) =>
      _client.rpc<String>(
        'register_notification_device',
        params: {'p_kinds': kinds, 'p_key': key},
      );

  @override
  Future<void> remove(String key) =>
      _client.rpc<void>('remove_notification_device', params: {'p_key': key});
}
