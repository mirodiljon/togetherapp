import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/home_widget/home_widget.dart';

class FakeHomeWidgetApi implements HomeWidgetApi {
  String? latest = 'couple/one.jpg';
  Object? fail;
  late Uint8List file;
  final downloads = <String>[];
  int questions = 0;

  @override
  Future<String?> latestPhoto(String coupleId) async {
    questions++;
    if (fail case final error?) throw error;
    return latest;
  }

  @override
  Future<Uint8List> download(String path) async {
    downloads.add(path);
    return file;
  }
}

/// Android's side: it remembers what it was told.
class FakePhone {
  bool isPlaced = true;
  String? photo;
  Map<Object?, Object?>? words;
  Map<Object?, Object?>? picture;
  final calls = <String>[];

  Future<Object?> answer(MethodCall call) async {
    if (call.method == 'widgetState') {
      return {'placed': isPlaced, 'photo': photo};
    }
    calls.add(call.method);
    switch (call.method) {
      case 'showWidget':
        words = call.arguments as Map<Object?, Object?>;
      case 'showWidgetPhoto':
        picture = call.arguments as Map<Object?, Object?>;
        photo = picture!['name'] as String?;
      case 'clearWidget':
        words = null;
        photo = null;
    }
    return null;
  }
}

Future<Uint8List> pngOf(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF8B78D6), ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  const channel = MethodChannel('together/phone');
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late FakeHomeWidgetApi api;
  late FakePhone phone;
  late HomeWidgetUpdater widget;

  setUp(() async {
    api = FakeHomeWidgetApi()..file = await pngOf(1600, 1200);
    phone = FakePhone();
    widget = HomeWidgetUpdater(api);
    messenger.setMockMethodCallHandler(channel, phone.answer);
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  HomeWidgetPlan plan({bool showPhoto = true, String language = 'uz'}) =>
      HomeWidgetPlan(
        coupleId: 'couple',
        since: DateTime(2026, 3, 4, 23, 30),
        showPhoto: showPhoto,
        languageCode: language,
      );

  test('shows the first day and the newest memory, made small', () async {
    await widget.update(plan());
    expect(phone.words, {
      'since': '2026-03-04',
      'day': 'kun birga',
      'days': 'kun birga',
    });
    expect(phone.picture!['name'], 'couple/one.jpg');
    expect(phone.picture!['width'], 640);
    expect(phone.picture!['height'], 480);
    expect((phone.picture!['rgba']! as Uint8List).length, 640 * 480 * 4);
  });

  test('downloads a picture once, and again only for a newer one', () async {
    await widget.update(plan());
    await widget.update(plan());
    expect(api.downloads, ['couple/one.jpg']);
    expect(phone.calls, ['showWidget', 'showWidgetPhoto']);

    api.latest = 'couple/two.jpg';
    await widget.update(plan());
    expect(phone.photo, 'couple/two.jpg');
  });

  test('uses no data while no widget is on the home screen', () async {
    phone.isPlaced = false;
    await widget.update(plan());
    expect(phone.words, isNotNull);
    expect(api.questions, 0);
  });

  test('takes the picture away when its switch is off', () async {
    await widget.update(plan());
    await widget.update(plan(showPhoto: false));
    expect(phone.photo, isNull);
    expect(api.questions, 1);
  });

  test('takes the picture away when the last memory is deleted', () async {
    await widget.update(plan());
    api.latest = null;
    await widget.update(plan());
    expect(phone.photo, isNull);
  });

  test('keeps the picture without a network', () async {
    await widget.update(plan());
    api.fail = Exception('offline');
    await widget.update(plan());
    expect(phone.photo, 'couple/one.jpg');
  });

  test('leaves nothing behind when switched off, and comes back', () async {
    await widget.update(plan());
    await widget.update(null);
    await widget.update(null);
    expect(phone.words, isNull);
    expect(phone.photo, isNull);
    expect(phone.calls.where((call) => call == 'clearWidget'), hasLength(1));

    await widget.update(plan(language: 'en'));
    expect(phone.words!['days'], 'days together');
    expect(phone.photo, 'couple/one.jpg');
  });

  test('of several at once only the last one counts', () async {
    await Future.wait([
      widget.update(plan()),
      widget.update(plan()),
      widget.update(plan(showPhoto: false)),
    ]);
    expect(api.questions, 0);
    expect(phone.calls, ['showWidget']);
  });
}
