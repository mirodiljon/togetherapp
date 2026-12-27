import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';

import 'arrival_place.dart';

/// Keeps my arrival places on this phone. Nothing here goes to the server or to
/// my partner.
class ArrivalPlaces extends ChangeNotifier {
  static const _key = 'arrival_places';

  List<ArrivalPlace> _places = const [];

  List<ArrivalPlace> get places => List.unmodifiable(_places);
  bool get isEmpty => _places.isEmpty;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    _read(prefs.getString(_key));
    notifyListeners();
  }

  void _read(String? raw) {
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _places = [for (final entry in decoded) ?ArrivalPlace.tryParse(entry)];
      }
    } catch (_) {
      // A broken store is treated as empty rather than crashing on open.
    }
  }

  Future<void> add({
    required String name,
    required LatLng point,
    double radiusMeters = 150,
  }) async {
    final place = ArrivalPlace(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name.trim(),
      point: point,
      radiusMeters: radiusMeters,
    );
    _places = [..._places, place];
    notifyListeners();
    await _save();
  }

  Future<void> remove(String id) async {
    _places = [
      for (final place in _places)
        if (place.id != id) place,
    ];
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode([for (final place in _places) place.toJson()]),
    );
  }
}
