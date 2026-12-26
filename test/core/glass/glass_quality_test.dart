import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:together/core/app_version.dart';
import 'package:together/core/glass/glass_quality.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const quick = Duration(milliseconds: 6);
  const slow = Duration(milliseconds: 24);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<GlassController> open() async {
    final glass = GlassController(canBend: false)..watching = true;
    addTearDown(glass.dispose);
    await glass.initialize();
    return glass;
  }

  void draw(GlassController glass, int frames, Duration raster) {
    for (var i = 0; i < frames; i++) {
      glass.addFrame(raster);
    }
  }

  Future<String?> stored() async =>
      (await SharedPreferences.getInstance()).getString('glass_quality');

  test('without the lens the panel is blurred', () async {
    expect((await open()).quality, GlassQuality.frosted);
  });

  test('a phone that keeps up keeps its glass', () async {
    final glass = await open();
    draw(glass, 60, slow); // The first frames are slow everywhere.
    draw(glass, 900, quick);
    expect(glass.quality, GlassQuality.frosted);
    expect(await stored(), isNull);
  });

  test('one slow moment changes nothing', () async {
    final glass = await open();
    draw(glass, 60, quick);
    draw(glass, 90, slow);
    draw(glass, 90, quick);
    draw(glass, 90, slow);
    draw(glass, 90, quick);
    expect(glass.quality, GlassQuality.frosted);
  });

  test('a phone that stutters gets a simpler panel, and keeps it', () async {
    final glass = await open();
    var changes = 0;
    glass.addListener(() => changes++);
    draw(glass, 60, quick);
    draw(glass, 180, slow);
    expect(glass.quality, GlassQuality.plain);
    expect(changes, 1);
    await pumpEventQueue();
    expect(await stored(), '$appVersion/plain');
    expect((await open()).quality, GlassQuality.plain);
  });

  test('slow frames of another page say nothing about the glass', () async {
    final glass = await open();
    glass.watching = false;
    draw(glass, 600, slow);
    expect(glass.quality, GlassQuality.frosted);
  });

  test('a new version of the app tries again', () async {
    SharedPreferences.setMockInitialValues({'glass_quality': '0.0.1/plain'});
    expect((await open()).quality, GlassQuality.frosted);
  });

  test('the switch: off is plain, on tries the best one again', () async {
    SharedPreferences.setMockInitialValues({
      'glass_quality': '$appVersion/plain',
    });
    final glass = await open();
    expect(glass.quality, GlassQuality.plain);
    glass.enabled = false;
    expect(glass.quality, GlassQuality.plain);
    glass.enabled = true;
    expect(glass.quality, GlassQuality.frosted);
    await pumpEventQueue();
    expect(await stored(), '$appVersion/liquid');
  });
}
