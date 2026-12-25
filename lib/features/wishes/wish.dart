import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/couple_list.dart';

/// One row of `wishes`: something the two people want to do together.
@immutable
class Wish implements CoupleItem {
  const Wish({
    required this.id,
    required this.title,
    required this.createdAt,
    this.doneAt,
  });

  factory Wish.fromRow(Map<String, dynamic> row) => Wish(
    id: row['id'].toString(),
    title: row['title']?.toString().trim() ?? '',
    createdAt: _time(row['created_at']) ?? DateTime(2000),
    doneAt: _time(row['done_at']),
  );

  static DateTime? _time(Object? value) =>
      DateTime.tryParse(value?.toString() ?? '')?.toLocal();

  @override
  final String id;
  final String title;
  final DateTime createdAt;

  /// When it came true, or null while it is still a wish.
  final DateTime? doneAt;

  bool get isDone => doneAt != null;

  /// What is still wished for first, the newest on top, then what came true.
  static List<Wish> sorted(Iterable<Wish> wishes) {
    return wishes.toList()..sort((a, b) {
      if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
      return (b.doneAt ?? b.createdAt).compareTo(a.doneAt ?? a.createdAt);
    });
  }
}

typedef WishesController = CoupleListController<Wish>;

CoupleListApi<Wish> supabaseWishes(
  SupabaseClient client, {
  required String coupleId,
  required String userId,
}) => SupabaseCoupleListApi(
  client,
  table: 'wishes',
  columns: 'id,title,created_at,done_at',
  fromRow: Wish.fromRow,
  coupleId: coupleId,
  userId: userId,
);
