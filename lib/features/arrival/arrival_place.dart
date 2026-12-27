import 'package:latlong2/latlong.dart' show LatLng;

/// A place I set on my own phone, such as home or work. When my partner's
/// shared location crosses into it, this phone tells me, while the app is open.
///
/// The places live only on this phone. They are never sent to the server or to
/// my partner, so my partner is never told which places I watch.
class ArrivalPlace {
  const ArrivalPlace({
    required this.id,
    required this.name,
    required this.point,
    this.radiusMeters = 150,
  });

  final String id;
  final String name;
  final LatLng point;

  /// How close the partner has to be, in metres, to count as there.
  final double radiusMeters;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'lat': point.latitude,
    'lng': point.longitude,
    'r': radiusMeters,
  };

  /// Reads one place back, or null when the stored shape is wrong, so one bad
  /// entry never loses the rest.
  static ArrivalPlace? tryParse(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final lat = (json['lat'] as num?)?.toDouble();
    final lng = (json['lng'] as num?)?.toDouble();
    final radius = (json['r'] as num?)?.toDouble();
    if (id is! String || name is! String || lat == null || lng == null) {
      return null;
    }
    return ArrivalPlace(
      id: id,
      name: name,
      point: LatLng(lat, lng),
      radiusMeters: radius == null || radius <= 0 ? 150 : radius,
    );
  }
}
