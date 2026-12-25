import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One day's question, as the signed-in person may see it.
///
/// The server leaves [partnerAnswer] out until both people have answered.
@immutable
class DailyQuestion {
  const DailyQuestion({
    required this.day,
    required this.uz,
    required this.en,
    this.myAnswer,
    this.partnerAnswered = false,
    this.partnerAnswer,
  });

  factory DailyQuestion.fromJson(Map<String, dynamic> json) => DailyQuestion(
    day: DateTime.parse('${json['day']}'),
    uz: '${json['uz']}',
    en: '${json['en']}',
    myAnswer: json['my_answer'] as String?,
    partnerAnswered: json['partner_answered'] == true,
    partnerAnswer: json['partner_answer'] as String?,
  );

  final DateTime day;
  final String uz;
  final String en;
  final String? myAnswer;
  final bool partnerAnswered;
  final String? partnerAnswer;

  bool get isAnswered => myAnswer != null;

  /// Both have answered, so both answers are open and stay as they are.
  bool get isOpen => isAnswered && partnerAnswered;
}

abstract interface class DailyQuestionApi {
  Future<DailyQuestion?> today();
  Future<DailyQuestion> answer(DateTime day, String text);

  /// Earlier days with at least one answer, the newest first.
  Future<List<DailyQuestion>> history({DateTime? before, required int limit});
}

class DailyQuestionController extends ChangeNotifier {
  DailyQuestionController(this._api, {this.pageSize = 20});

  final DailyQuestionApi _api;
  final int pageSize;

  DailyQuestion? _today;
  List<DailyQuestion> _history = const [];
  Object? _error;
  bool _loading = false;
  bool _loadedOnce = false;
  bool _historyLoading = false;
  bool _historyStarted = false;
  bool _hasMore = true;
  bool _disposed = false;

  DailyQuestion? get today => _today;
  List<DailyQuestion> get history => _history;
  Object? get error => _error;
  bool get isFirstLoad => !_loadedOnce && _error == null;
  bool get hasMore => _historyStarted && _hasMore;

  /// Loads today's question, and the earlier ones again if they were open.
  Future<void> reload() async {
    if (_loading) return;
    _loading = true;
    try {
      _today = await _api.today();
      _error = null;
      _loadedOnce = true;
      if (_historyStarted) unawaited(_loadHistory(fromStart: true));
    } catch (error) {
      _error = error;
    } finally {
      _loading = false;
      _changed();
    }
  }

  /// The earlier questions are only loaded when somebody looks at them.
  void openHistory() {
    if (!_historyStarted) unawaited(_loadHistory(fromStart: true));
  }

  Future<void> loadMore() async {
    if (_historyStarted && _hasMore) await _loadHistory(fromStart: false);
  }

  Future<void> _loadHistory({required bool fromStart}) async {
    if (_historyLoading) return;
    _historyLoading = true;
    _historyStarted = true;
    try {
      final page = await _api.history(
        before: fromStart ? null : _history.lastOrNull?.day,
        limit: pageSize,
      );
      _history = fromStart ? page : [..._history, ...page];
      _hasMore = page.length == pageSize;
    } catch (error) {
      // Scrolling or opening the page again retries.
      if (kDebugMode) debugPrint('Earlier questions: $error');
      if (_history.isEmpty) _historyStarted = false;
    } finally {
      _historyLoading = false;
      _changed();
    }
  }

  /// Stores the answer to [question]. Throws when it was not stored.
  Future<void> answer(DailyQuestion question, String text) async {
    final stored = await _api.answer(question.day, text.trim());
    if (_today?.day == stored.day) _today = stored;
    _history = [
      for (final old in _history)
        if (old.day == stored.day) stored else old,
    ];
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class SupabaseDailyQuestionApi implements DailyQuestionApi {
  const SupabaseDailyQuestionApi(this._client);

  final SupabaseClient _client;

  static String _day(DateTime day) =>
      DateFormat('yyyy-MM-dd', 'en').format(day);

  @override
  Future<DailyQuestion?> today() async {
    final json = await _client.rpc<dynamic>('get_daily_question');
    return json is Map<String, dynamic> ? DailyQuestion.fromJson(json) : null;
  }

  @override
  Future<DailyQuestion> answer(DateTime day, String text) async {
    final json = await _client.rpc<Map<String, dynamic>>(
      'answer_daily_question',
      params: {'p_day': _day(day), 'p_answer': text},
    );
    return DailyQuestion.fromJson(json);
  }

  @override
  Future<List<DailyQuestion>> history({
    DateTime? before,
    required int limit,
  }) async {
    final rows = await _client.rpc<List<dynamic>>(
      'list_daily_questions',
      params: {
        'p_before': before == null ? null : _day(before),
        'p_limit': limit,
      },
    );
    return [
      for (final row in rows)
        DailyQuestion.fromJson(row as Map<String, dynamic>),
    ];
  }
}
