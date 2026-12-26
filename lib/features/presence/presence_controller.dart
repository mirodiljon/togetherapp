import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// What the presence feature needs from the backend. Tests replace it.
abstract interface class PresenceApi {
  /// Returns false when the server answers that there is no pair any more.
  Future<bool> beat();
  Future<void> clear();

  /// `last_seen_at` of both members, by user id.
  Future<Map<String, DateTime>> lastSeen(String coupleId);

  /// Calls [onSeen] with the server's time whenever the partner's row is
  /// written, and [onGone] when it is removed. Returns a function that ends the subscription.
  Future<void> Function() watch({
    required String coupleId,
    required String partnerId,
    required ValueChanged<DateTime?> onSeen,
    required VoidCallback onGone,
  });
}

/// Keeps the person's own "online" mark fresh while the app is open, and knows
/// whether the partner is online.
///
/// It lives above the tabs: being on the map or in the diary counts as online
/// just as much as having the chat open.
class PresenceController extends ChangeNotifier {
  PresenceController(this._api, {this.onPairEnded, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const beatInterval = Duration(seconds: 25);

  /// Three missed beats.
  static const onlineWindow = Duration(seconds: 75);

  final PresenceApi _api;
  final DateTime Function() _now;

  /// The partner may agree to end the pair while this app is open. Nothing
  /// else tells the app, so the beat that is sent anyway does.
  final VoidCallback? onPairEnded;

  String? _coupleId;
  String? _partnerId;
  String? _myId;
  Timer? _timer;
  Future<void> Function()? _unwatch;
  final ValueNotifier<DateTime?> _partnerOpenAt = ValueNotifier(null);
  DateTime? _partnerSeenAt;
  bool _partnerOnline = false;
  bool _active = false;
  bool _disposed = false;

  bool get partnerOnline => _partnerOnline;

  /// The last moment, by the server's clock, when the partner's app was open.
  /// Whatever was written before it has reached their phone.
  ValueListenable<DateTime?> get partnerOpenAt => _partnerOpenAt;

  /// In the phone's own clock, or `null` when it isn't known.
  DateTime? get partnerSeenAt => _partnerSeenAt;

  /// Follows a new pair. Pass nulls when there is none.
  void setPair({String? coupleId, String? partnerId, String? myId}) {
    if (coupleId == _coupleId && partnerId == _partnerId && myId == _myId) {
      return;
    }
    final wasActive = _active;
    _stop();
    _coupleId = coupleId;
    _partnerId = partnerId;
    _myId = myId;
    _partnerSeenAt = null;
    _partnerOpenAt.value = null;
    _setOnline(false);
    if (wasActive) resume();
  }

  /// The app came to the front.
  void resume() {
    _active = true;
    if (_coupleId == null || _partnerId == null || _timer != null) return;
    _unwatch = _api.watch(
      coupleId: _coupleId!,
      partnerId: _partnerId!,
      onSeen: (at) {
        _partnerSeenAt = _now();
        if (at != null) _partnerOpenAt.value = at;
        _setOnline(true);
      },
      onGone: () => _setOnline(false),
    );
    _timer = Timer.periodic(beatInterval, (_) => tick());
    unawaited(tick(sync: true));
  }

  /// The app went to the background: say so at once instead of letting the
  /// partner wait for the mark to run out.
  void pause() {
    if (!_active) return;
    _active = false;
    final hadPair = _timer != null;
    _stop();
    _setOnline(false);
    if (hadPair) unawaited(_quietly(_api.clear));
  }

  @visibleForTesting
  Future<void> tick({bool sync = false}) async {
    final coupleId = _coupleId;
    if (coupleId == null || !_active) return;
    var paired = true;
    await _quietly(() async => paired = await _api.beat());
    if (_disposed || coupleId != _coupleId) return;
    if (!paired) {
      _setOnline(false);
      onPairEnded?.call();
      return;
    }

    final seen = _partnerSeenAt;
    final goingStale =
        _partnerOnline &&
        (seen == null || _now().difference(seen) > beatInterval * 2);
    // Realtime normally tells us about the partner. Ask the table only at the
    // start, and before calling somebody offline because of a missed event.
    if (sync || goingStale || !_partnerOnline) {
      await _quietly(() => _sync(coupleId));
    }
    if (_disposed || coupleId != _coupleId) return;
    final latest = _partnerSeenAt;
    if (latest == null || _now().difference(latest) > onlineWindow) {
      _setOnline(false);
    }
  }

  Future<void> _sync(String coupleId) async {
    final rows = await _api.lastSeen(coupleId);
    if (_disposed || coupleId != _coupleId || !_active) return;
    final mine = rows[_myId];
    final partner = rows[_partnerId];
    if (partner == null) {
      _setOnline(false);
      return;
    }
    _partnerOpenAt.value = partner;
    // Both times come from the server. My own mark was written a moment ago,
    // so it stands for "now" there: a phone with a wrong clock still gets the
    // right answer.
    final serverNow = mine ?? _now();
    var age = serverNow.difference(partner);
    if (age.isNegative) age = Duration.zero;
    _partnerSeenAt = _now().subtract(age);
    _setOnline(age <= onlineWindow);
  }

  void _setOnline(bool value) {
    if (_disposed || _partnerOnline == value) return;
    _partnerOnline = value;
    notifyListeners();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
    final unwatch = _unwatch;
    _unwatch = null;
    if (unwatch != null) unawaited(_quietly(unwatch));
  }

  Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      // Presence is an extra. The next beat tries again.
      if (kDebugMode) debugPrint('Presence: $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stop();
    _partnerOpenAt.dispose();
    super.dispose();
  }
}

class SupabasePresenceApi implements PresenceApi {
  const SupabasePresenceApi(this._client);

  final SupabaseClient _client;

  @override
  Future<bool> beat() async {
    try {
      await _client.rpc<void>('update_my_presence');
      return true;
    } on PostgrestException catch (error) {
      // The function's own "no": it raises nothing else.
      if (error.code == 'P0001') return false;
      rethrow;
    }
  }

  @override
  Future<void> clear() => _client.rpc('clear_my_presence');

  @override
  Future<Map<String, DateTime>> lastSeen(String coupleId) async {
    final rows = await _client
        .from('couple_presence')
        .select('user_id, last_seen_at')
        .eq('couple_id', coupleId);
    return {
      for (final row in rows)
        '${row['user_id']}': ?DateTime.tryParse('${row['last_seen_at']}'),
    };
  }

  @override
  Future<void> Function() watch({
    required String coupleId,
    required String partnerId,
    required ValueChanged<DateTime?> onSeen,
    required VoidCallback onGone,
  }) {
    void handle(PostgresChangePayload payload) {
      if (payload.eventType == PostgresChangeEvent.delete) {
        // A delete event only carries the primary key, and Realtime can't
        // filter it, so the check for "is this my partner" happens here.
        if (payload.oldRecord['user_id'] == partnerId) onGone();
      } else if (payload.newRecord['user_id'] == partnerId) {
        onSeen(DateTime.tryParse('${payload.newRecord['last_seen_at']}'));
      }
    }

    final channel = _client
        .channel('presence-$coupleId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'couple_presence',
          callback: handle,
        )
        .subscribe();
    return () => _client.removeChannel(channel);
  }
}
