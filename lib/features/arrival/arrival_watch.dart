import 'package:latlong2/latlong.dart' show LatLng;

import '../location/shared_location.dart' show metersBetween;
import 'arrival_place.dart';

/// Watches my partner's position against my places and names a place the moment
/// they cross into it from outside. It runs only while this app is open and
/// receiving my partner's location, so it reports the arrival it sees, never a
/// past one.
class ArrivalWatch {
  final Set<String> _inside = {};
  bool _seeded = false;

  /// My partner left the map (stopped sharing, or no position yet). The next
  /// position seeds the watch again, so a partner who is already inside a place
  /// when they come back is not reported as a fresh arrival.
  void reset() {
    _inside.clear();
    _seeded = false;
  }

  /// Returns the places my partner has just entered. It is empty on the first
  /// position after a reset, so a partner who is already inside a place when
  /// the app opens is not reported as having just arrived.
  List<ArrivalPlace> observe(LatLng partner, List<ArrivalPlace> places) {
    final now = <String>{};
    for (final place in places) {
      if (metersBetween(partner, place.point) <= place.radiusMeters) {
        now.add(place.id);
      }
    }
    if (!_seeded) {
      _inside
        ..clear()
        ..addAll(now);
      _seeded = true;
      return const [];
    }
    final entered = [
      for (final place in places)
        if (now.contains(place.id) && !_inside.contains(place.id)) place,
    ];
    _inside
      ..clear()
      ..addAll(now);
    return entered;
  }
}
