import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:together/features/arrival/arrival_place.dart';
import 'package:together/features/arrival/arrival_watch.dart';

void main() {
  // A place in Tashkent, and points inside and far outside its 150 m ring.
  const home = ArrivalPlace(
    id: 'home',
    name: 'Uy',
    point: LatLng(41.0, 69.0),
    radiusMeters: 150,
  );
  const work = ArrivalPlace(
    id: 'work',
    name: 'Ish',
    point: LatLng(41.3, 69.3),
    radiusMeters: 150,
  );
  const inside = LatLng(41.0, 69.0);
  const faraway = LatLng(41.1, 69.1); // kilometres from both places
  final places = [home, work];

  test('the first position never fires, even inside a place', () {
    final watch = ArrivalWatch();
    expect(watch.observe(inside, places), isEmpty);
  });

  test('crossing in from outside fires once', () {
    final watch = ArrivalWatch();
    expect(watch.observe(faraway, places), isEmpty); // seed: outside
    expect(watch.observe(inside, places), [home]); // entered
    expect(watch.observe(inside, places), isEmpty); // still inside, no repeat
  });

  test('leaving and coming back fires again', () {
    final watch = ArrivalWatch();
    watch.observe(faraway, places);
    expect(watch.observe(inside, places), [home]);
    expect(watch.observe(faraway, places), isEmpty); // left
    expect(watch.observe(inside, places), [home]); // arrived again
  });

  test('entering reports only the place entered', () {
    final watch = ArrivalWatch();
    watch.observe(faraway, places);
    final entered = watch.observe(const LatLng(41.3, 69.3), places);
    expect(entered, [work]);
  });

  test('reset makes the next position a fresh seed', () {
    final watch = ArrivalWatch();
    watch.observe(faraway, places);
    expect(watch.observe(inside, places), [home]);
    watch.reset();
    expect(watch.observe(inside, places), isEmpty); // seeded again
    expect(watch.observe(inside, places), isEmpty);
  });

  test('a place removed between calls is not reported', () {
    final watch = ArrivalWatch();
    watch.observe(faraway, places);
    // Only work is watched now; being at home fires nothing.
    expect(watch.observe(inside, [work]), isEmpty);
  });
}
