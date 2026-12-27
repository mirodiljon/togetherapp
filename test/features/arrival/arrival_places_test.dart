import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:together/features/arrival/arrival_places.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('starts empty and adds a place that persists', () async {
    SharedPreferences.setMockInitialValues({});
    final places = ArrivalPlaces();
    await places.initialize();
    expect(places.isEmpty, isTrue);

    await places.add(name: 'Uy', point: const LatLng(41.0, 69.0));
    expect(places.places, hasLength(1));
    expect(places.places.single.name, 'Uy');
    expect(places.places.single.radiusMeters, 150);

    // A fresh controller reads the same store back.
    final again = ArrivalPlaces();
    await again.initialize();
    expect(again.places, hasLength(1));
    expect(again.places.single.name, 'Uy');
  });

  test('removes a place by id', () async {
    SharedPreferences.setMockInitialValues({});
    final places = ArrivalPlaces();
    await places.initialize();
    await places.add(name: 'Uy', point: const LatLng(41.0, 69.0));
    await places.add(name: 'Ish', point: const LatLng(41.3, 69.3));
    final homeId = places.places.first.id;
    await places.remove(homeId);
    expect(places.places, hasLength(1));
    expect(places.places.single.name, 'Ish');
  });

  test('a broken stored entry is skipped, the rest survive', () async {
    SharedPreferences.setMockInitialValues({
      'arrival_places': jsonEncode([
        {'id': 'a', 'name': 'Uy', 'lat': 41.0, 'lng': 69.0, 'r': 200},
        {'id': 'b', 'name': 'Bad'}, // no coordinates
        'not a map',
      ]),
    });
    final places = ArrivalPlaces();
    await places.initialize();
    expect(places.places, hasLength(1));
    expect(places.places.single.radiusMeters, 200);
  });

  test('a corrupt store reads as empty, not a crash', () async {
    SharedPreferences.setMockInitialValues({'arrival_places': 'not json'});
    final places = ArrivalPlaces();
    await places.initialize();
    expect(places.isEmpty, isTrue);
  });
}
