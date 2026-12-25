import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

/// Two minutes without news: no longer "live".
const locationStaleAfter = Duration(minutes: 2);

/// One row of `shared_locations`. While the phone is still looking for its
/// position there is no [point].
@immutable
class SharedLocation {
  const SharedLocation({
    required this.userId,
    required this.point,
    required this.updatedAt,
    this.expiresAt,
  });

  final String userId;
  final LatLng? point;
  final DateTime updatedAt;

  /// The server hides the row from then on.
  final DateTime? expiresAt;

  bool isStale(DateTime now) => now.difference(updatedAt) > locationStaleAfter;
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
