import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/couple_list.dart';

enum DateKind {
  birthday,
  anniversary,
  other;

  static DateKind parse(Object? name) =>
      values.asNameMap()[name?.toString()] ?? other;
}

/// One row of `important_dates`.
@immutable
class ImportantDate implements CoupleItem {
  const ImportantDate({
    required this.id,
    required this.title,
    required this.kind,
    required this.date,
    required this.repeats,
  });

  factory ImportantDate.fromRow(Map<String, dynamic> row) => ImportantDate(
    id: row['id'].toString(),
    title: row['title']?.toString().trim() ?? '',
    kind: DateKind.parse(row['kind']),
    date:
        DateTime.tryParse(row['event_date']?.toString() ?? '') ??
        DateTime(2000),
    repeats: row['repeats_yearly'] != false,
  );

  @override
  final String id;
  final String title;
  final DateKind kind;

  /// The day it happened, or will happen. It carries no time.
  final DateTime date;
  final bool repeats;

  static Map<String, dynamic> values({
    required String title,
    required DateKind kind,
    required DateTime date,
    required bool repeats,
  }) => {
    'title': title,
    'kind': kind.name,
    'event_date': DateFormat('yyyy-MM-dd', 'en').format(date),
    'repeats_yearly': repeats,
  };

  /// The day to count to: today or later. Null once a single day is over.
  DateTime? next(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    if (!repeats || date.isAfter(today)) {
      return date.isBefore(today) ? null : date;
    }
    final thisYear = _inYear(today.year);
    return thisYear.isBefore(today) ? _inYear(today.year + 1) : thisYear;
  }

  /// Whole days until [next], or since a single day that is over (negative).
  int daysLeft(DateTime now) {
    final target = next(now) ?? date;
    // Counted in UTC, because a day with a clock change is not 24 hours long.
    return DateTime.utc(
      target.year,
      target.month,
      target.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  }

  /// How many years it will be on that day. Null when that says nothing.
  int? yearsOn(DateTime now) {
    final target = next(now);
    if (target == null || !repeats) return null;
    final years = target.year - date.year;
    return years > 0 ? years : null;
  }

  /// February 29 is kept on February 28 in the years that don't have it.
  DateTime _inYear(int year) {
    final day = DateTime(year, date.month, date.day);
    return day.month == date.month ? day : DateTime(year, date.month + 1, 0);
  }

  /// The nearest first, then the days that are over, the latest of them first.
  static List<ImportantDate> sorted(
    Iterable<ImportantDate> dates,
    DateTime now,
  ) {
    return dates.toList()..sort((a, b) {
      final left = a.next(now);
      final right = b.next(now);
      final byDay = switch ((left, right)) {
        (null, null) => b.date.compareTo(a.date),
        (null, _) => 1,
        (_, null) => -1,
        (final l?, final r?) => l.compareTo(r),
      };
      return byDay != 0 ? byDay : a.title.compareTo(b.title);
    });
  }
}

typedef DatesController = CoupleListController<ImportantDate>;

CoupleListApi<ImportantDate> supabaseDates(
  SupabaseClient client, {
  required String coupleId,
  required String userId,
}) => SupabaseCoupleListApi(
  client,
  table: 'important_dates',
  columns: 'id,title,kind,event_date,repeats_yearly',
  fromRow: ImportantDate.fromRow,
  coupleId: coupleId,
  userId: userId,
);
