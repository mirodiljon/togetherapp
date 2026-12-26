import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' show LatLng;

/// Two minutes without news: no longer "live".
const locationStaleAfter = Duration(minutes: 2);

/// A phone that lies still says so and then sends only every five minutes. One
/// lost message doesn't make its place an old one.
const restingStaleAfter = Duration(minutes: 11);

/// One row of `shared_locations`. While the phone is still looking for its
/// position there is no [point].
@immutable
class SharedLocation {
  const SharedLocation({
    required this.userId,
    required this.point,
    required this.updatedAt,
    this.expiresAt,
    this.isUntilStopped = false,
    this.isResting = false,
    this.batteryLevel,
    this.isCharging = false,
  });

  final String userId;
  final LatLng? point;
  final DateTime updatedAt;

  /// The server hides the row from then on.
  final DateTime? expiresAt;

  /// Shared without an end. Then [expiresAt] moves on with every new place.
  final bool isUntilStopped;

  /// The phone lies still.
  final bool isResting;

  /// The phone's battery, 0..100, when it shares it. Null means it doesn't.
  final int? batteryLevel;

  /// The phone is charging.
  final bool isCharging;

  bool isStale(DateTime now) =>
      now.difference(updatedAt) >
      (isResting ? restingStaleAfter : locationStaleAfter);
  bool isExpired(DateTime now) => expiresAt != null && !expiresAt!.isAfter(now);

  /// Null for anything that isn't a usable position.
  static SharedLocation? tryParse(Map<String, dynamic> row) {
    final latitude = row['latitude'];
    final longitude = row['longitude'];
    final updatedAt = DateTime.tryParse('${row['updated_at']}');
    if (updatedAt == null || row['user_id'] == null) return null;
    if ((latitude == null) != (longitude == null)) return null;
    LatLng? point;
    if (latitude != null) {
      if (latitude is! num || longitude is! num) return null;
      if (latitude.abs() > 90 || longitude.abs() > 180) return null;
      point = LatLng(latitude.toDouble(), longitude.toDouble());
    }
    return SharedLocation(
      userId: '${row['user_id']}',
      point: point,
      updatedAt: updatedAt.toLocal(),
      expiresAt: DateTime.tryParse('${row['sharing_expires_at']}')?.toLocal(),
      // An older server has none of these.
      isUntilStopped: row['until_stopped'] == true,
      isResting: row['resting'] == true,
      batteryLevel: switch (row['battery']) {
        final num level when level >= 0 && level <= 100 => level.round(),
        _ => null,
      },
      isCharging: row['charging'] == true,
    );
  }
}

double metersBetween(LatLng a, LatLng b) => Geolocator.distanceBetween(
  a.latitude,
  a.longitude,
  b.latitude,
  b.longitude,
);

/// "40 m", "1.2 km", "350 km".
String distanceLabel(double meters) {
  if (meters < 1000) return '${(meters / 10).round() * 10} m';
  final km = meters / 1000;
  return '${km < 10 ? km.toStringAsFixed(1) : km.round()} km';
}
