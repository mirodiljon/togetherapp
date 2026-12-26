import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/couple_changes.dart';
import 'location_problem.dart';
import 'location_sharing_service.dart';
import 'shared_location.dart';

/// Where the shared locations come from. Tests replace it.
abstract interface class LocationFeed {
  Future<List<SharedLocation>> load();
  VoidCallback listen({
    required ValueChanged<SharedLocation> onMoved,
    required ValueChanged<String> onStopped,
  });
}

class SupabaseLocationFeed implements LocationFeed {
  const SupabaseLocationFeed(this._client, this.coupleId);

  final SupabaseClient _client;
  final String coupleId;

  static const _table = 'shared_locations';

  @override
  Future<List<SharedLocation>> load() async {
    final rows = await _client
        .from(_table)
        .select(
          'user_id, latitude, longitude, updated_at, sharing_expires_at, '
          'until_stopped, resting, battery, charging',
        )
        .eq('couple_id', coupleId);
    return [for (final row in rows) ?SharedLocation.tryParse(row)];
  }

  @override
  VoidCallback listen({
    required ValueChanged<SharedLocation> onMoved,
    required ValueChanged<String> onStopped,
  }) {
    final channel = _client
        .channel('locations_$coupleId')
        .onCoupleChanges(
          table: _table,
          coupleId: coupleId,
          onStored: (row) {
            final location = SharedLocation.tryParse(row);
            if (location != null) onMoved(location);
          },
          onDeleted: (key) => onStopped('${key['user_id']}'),
        )
        .subscribe();
    return () => unawaited(_client.removeChannel(channel));
  }
}

/// Both people's locations, and the switch for my own.
class LocationController extends ChangeNotifier {
  LocationController({
    required this._feed,
    required this._sharing,
    required this.userId,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final LocationFeed _feed;
  final LocationSharing _sharing;
  final String userId;
  final DateTime Function() _now;

  final Map<String, SharedLocation> _byUser = {};
  VoidCallback? _stopListening;
  StreamSubscription<LocationProblem?>? _events;
  Timer? _timer;
  int _ticks = 0;
  bool _loadedOnce = false;
  bool _running = false;
  bool _busy = false;
  bool _disposed = false;
  Object? _error;
  Object? _notice;
  LatLng? _here;
  bool _findingMe = false;

  bool get isFirstLoad => !_loadedOnce && _error == null;
  bool get isBusy => _busy;

  /// Why the locations could not be read.
  Object? get error => _error;

  /// The last problem with my own sharing. It goes away once sending works.
  Object? get notice => _notice;

  SharedLocation? get mine => _visible(_byUser[userId]);
  SharedLocation? get partner => _visible(
    _byUser.values.where((location) => location.userId != userId).firstOrNull,
  );

  /// Where I am: as shared, or as only this screen knows it.
  LatLng? get myPoint => mine?.point ?? _here;
  bool get isFindingMe => _findingMe;

  /// Also true when only the last point is left on the server, for example
  /// after the phone was restarted: that can be stopped as well.
  bool get isSharing => _running || mine != null;
  bool get isRunning => _running;

  bool isLive(SharedLocation? location) =>
      location?.point != null && !location!.isStale(_now());

  DateTime get now => _now();

  // The server already hides an expired location, but says nothing at that
  // moment, so the screen has to drop it by itself.
  SharedLocation? _visible(SharedLocation? location) =>
      location == null || location.isExpired(_now()) ? null : location;

  void start() {
    _events = _sharing.events.listen(_onEvent);
    unawaited(_sharing.resumeIfNeeded());
    resume();
  }

  /// The app came to the front.
  void resume() {
    _stopListening ??= _feed.listen(
      onMoved: (location) {
        _byUser[location.userId] = location;
        _changed();
      },
      onStopped: (userId) {
        if (_byUser.remove(userId) != null) _changed();
      },
    );
    _timer ??= Timer.periodic(const Duration(seconds: 20), (_) => tick());
    unawaited(reload());
    unawaited(_checkRunning());
  }

  void pause() {
    _stopListening?.call();
    _stopListening = null;
    _timer?.cancel();
    _timer = null;
    // It isn't followed, so it would be wrong by the time somebody is back.
    _here = null;
  }

  @visibleForTesting
  void tick() {
    // "Live" and "3 minutes ago" change with time alone.
    _changed();
    unawaited(_checkRunning());
    // A missed event must not leave somebody on the map who has stopped.
    if (++_ticks % 3 == 0) unawaited(reload());
  }

  Future<void> reload() async {
    try {
      final locations = await _feed.load();
      _byUser
        ..clear()
        ..addEntries(locations.map((item) => MapEntry(item.userId, item)));
      _loadedOnce = true;
      _error = null;
    } catch (error) {
      _error = error;
    }
    _changed();
  }

  Future<bool> share({
    required String languageCode,
    bool untilStopped = false,
  }) => _do(
    () =>
        _sharing.start(languageCode: languageCode, untilStopped: untilStopped),
  );

  /// Which background permissions a no-end sharing still needs.
  Future<Set<BackgroundNeed>> missingForBackground() =>
      _sharing.missingForBackground();

  /// Asks Android for one of them.
  Future<void> allow(BackgroundNeed need) => _sharing.allow(need);

  Future<bool> extend() => _do(_sharing.extend);

  /// Puts me on my own map. The partner sees nothing of it.
  Future<bool> findMe() async {
    if (_findingMe) return false;
    _findingMe = true;
    _notice = null;
    _changed();
    try {
      final here = await _sharing.whereAmI();
      if (_timer != null) _here = here;
      return _here != null;
    } catch (error) {
      _notice = error;
      return false;
    } finally {
      _findingMe = false;
      _changed();
    }
  }

  Future<bool> stop() => _do(() async {
    try {
      await _sharing.stop();
    } finally {
      _byUser.remove(userId);
    }
  });

  Future<void> openSettingsFor(LocationProblem problem) =>
      _sharing.openSettingsFor(problem);

  Future<bool> _do(Future<void> Function() action) async {
    if (_busy) return false;
    _busy = true;
    _notice = null;
    _changed();
    try {
      await action();
      return true;
    } catch (error) {
      _notice = error;
      return false;
    } finally {
      _busy = false;
      await _checkRunning();
      await reload();
    }
  }

  void _onEvent(LocationProblem? problem) {
    _notice = problem == null ? null : LocationException(problem);
    _changed();
    unawaited(_checkRunning());
  }

  Future<void> _checkRunning() async {
    bool running;
    try {
      running = await _sharing.isRunning();
    } catch (_) {
      running = false;
    }
    if (running == _running) return;
    _running = running;
    _changed();
    if (!running) unawaited(reload());
  }

  void _changed() {
    // Must not come back as an old place after the sharing ends.
    if (mine?.point != null) _here = null;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    unawaited(_events?.cancel());
    _sharing.dispose();
    super.dispose();
  }
}
