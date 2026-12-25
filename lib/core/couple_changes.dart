import 'package:supabase_flutter/supabase_flutter.dart';

extension CoupleChanges on RealtimeChannel {
  /// Every change to this couple's rows of [table].
  ///
  /// Deletions are listened to without a filter. A delete event carries only
  /// the primary key, so a filter on the couple would silently drop it and a
  /// deleted row would stay on the partner's screen. [onDeleted] can therefore
  /// see keys of other couples' rows and must ignore the ones it doesn't know.
  RealtimeChannel onCoupleChanges({
    required String table,
    required String coupleId,
    required void Function(Map<String, dynamic> row) onStored,
    required void Function(Map<String, dynamic> key) onDeleted,
  }) {
    final mine = PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'couple_id',
      value: coupleId,
    );
    for (final event in [
      PostgresChangeEvent.insert,
      PostgresChangeEvent.update,
    ]) {
      onPostgresChanges(
        event: event,
        schema: 'public',
        table: table,
        filter: mine,
        callback: (payload) => onStored(payload.newRecord),
      );
    }
    return onPostgresChanges(
      event: PostgresChangeEvent.delete,
      schema: 'public',
      table: table,
      callback: (payload) => onDeleted(payload.oldRecord),
    );
  }
}
