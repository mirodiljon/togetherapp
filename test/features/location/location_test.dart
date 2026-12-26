import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' show LocationAccuracy;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:together/core/glass/glass_tab_bar.dart';
import 'package:together/features/location/location_controller.dart';
import 'package:together/features/location/location_map.dart';
import 'package:together/features/location/location_problem.dart';
import 'package:together/features/location/location_screen.dart';
import 'package:together/features/location/location_sharing_service.dart';
import 'package:together/features/location/shared_location.dart';
import 'package:together/features/location/battery_reader.dart';
import 'package:together/features/location/sharing_loop.dart';

import '../../support/app.dart';

class FakeFeed implements LocationFeed {
  List<SharedLocation> rows = [];
  Object? error;
  int loads = 0;
  ValueChanged<SharedLocation>? onMoved;
  ValueChanged<String>? onStopped;

  @override
  Future<List<SharedLocation>> load() async {
    loads++;
    if (error case final error?) throw error;
    return [...rows];
  }

  @override
  VoidCallback listen({
    required ValueChanged<SharedLocation> onMoved,
    required ValueChanged<String> onStopped,
  }) {
    this.onMoved = onMoved;
    this.onStopped = onStopped;
    return () {
      this.onMoved = null;
      this.onStopped = null;
    };
  }
}

class FakeSharing implements LocationSharing {
  final problems = StreamController<LocationProblem?>.broadcast();
  bool running = false;
  Object? failure;
  final calls = <String>[];
  VoidCallback? onStart;

  @override
  Stream<LocationProblem?> get events => problems.stream;

  @override
  Future<bool> isRunning() async => running;

  Set<BackgroundNeed> missing = const {};

  @override
  Future<void> start({
    required String languageCode,
    bool untilStopped = false,
  }) async {
    calls.add('start $languageCode${untilStopped ? ' forever' : ''}');
    if (failure case final failure?) throw failure;
    running = true;
    onStart?.call();
  }

  @override
  Future<void> resumeIfNeeded() async {}

  @override
  Future<Set<BackgroundNeed>> missingForBackground() async => missing;

  @override
  Future<void> allow(BackgroundNeed need) async {
    calls.add('allow ${need.name}');
    missing = missing.difference({need});
  }

  @override
  Future<LatLng> whereAmI() async {
    calls.add('where');
    if (failure case final failure?) throw failure;
    return const LatLng(41.3, 69.2);
  }

  @override
  Future<void> extend() async => calls.add('extend');

  @override
  Future<void> stop() async {
    calls.add('stop');
    running = false;
    if (failure case final failure?) throw failure;
  }

  @override
  Future<void> openSettingsFor(LocationProblem problem) async =>
      calls.add('settings ${problem.name}');

  @override
  void dispose() => unawaited(problems.close());
}

SharedLocation at(
  String user,
  DateTime updatedAt, {
  LatLng? point = const LatLng(41.3, 69.2),
  DateTime? expiresAt,
}) => SharedLocation(
  userId: user,
  point: point,
  updatedAt: updatedAt,
  expiresAt: expiresAt,
);

void main() {
  final noon = DateTime(2026, 12, 20, 12);

  group('SharedLocation', () {
    Map<String, dynamic> row({Object? lat = 41.3, Object? lng = 69.2}) => {
      'user_id': 'me',
      'latitude': lat,
      'longitude': lng,
      'updated_at': '2026-12-20T07:00:00Z',
      'sharing_expires_at': '2026-12-20T08:00:00Z',
    };

    test('reads a row', () {
      final location = SharedLocation.tryParse(row())!;
      expect(location.point, const LatLng(41.3, 69.2));
      expect(location.updatedAt.toUtc(), DateTime.utc(2026, 12, 20, 7));
      expect(location.isExpired(DateTime.utc(2026, 12, 20, 7, 59)), isFalse);
      expect(location.isExpired(DateTime.utc(2026, 12, 20, 8)), isTrue);
    });

    test('a row without a position is somebody still being located', () {
      expect(SharedLocation.tryParse(row(lat: null, lng: null))!.point, isNull);
    });

    test('refuses half a position and impossible places', () {
      expect(SharedLocation.tryParse(row(lat: null)), isNull);
      expect(SharedLocation.tryParse(row(lat: 91)), isNull);
      expect(SharedLocation.tryParse(row(lng: 'x')), isNull);
    });

    test('distances read like people say them', () {
      expect(distanceLabel(42), '40 m');
      expect(distanceLabel(1240), '1.2 km');
      expect(distanceLabel(351000), '351 km');
    });

    test('reads the battery when the row carries it', () {
      final full = SharedLocation.tryParse({
        ...row(),
        'battery': 72,
        'charging': true,
      })!;
      expect(full.batteryLevel, 72);
      expect(full.isCharging, isTrue);
      final none = SharedLocation.tryParse(row())!;
      expect(none.batteryLevel, isNull);
      expect(none.isCharging, isFalse);
      expect(
        SharedLocation.tryParse({...row(), 'battery': 150})!.batteryLevel,
        isNull,
      );
    });
  });

  group('SharingLoop', () {
    late DateTime now;
    late Fix here;
    late double roughAccuracy;
    late List<LocationAccuracy> looks;
    late List<Fix> sent;
    late bool offline;
    late SharingLoop loop;

    setUp(() {
      now = noon;
      here = const Fix(41.3, 69.2, accuracy: 8);
      roughAccuracy = 30;
      looks = [];
      sent = [];
      offline = false;
      loop = SharingLoop(
        now: () => now,
        find: (accuracy) async {
          looks.add(accuracy);
          return accuracy == LocationAccuracy.high
              ? here
              : Fix(here.latitude, here.longitude, accuracy: roughAccuracy);
        },
        send: (fix, isResting, battery) async {
          if (offline) throw Exception('offline');
          sent.add(fix);
        },
      );
    });

    /// The service wakes up every 20 seconds.
    Future<void> run(Duration time, {void Function()? before}) async {
      for (var i = 0; i < time.inSeconds ~/ 20; i++) {
        before?.call();
        try {
          await loop.step();
        } on Exception {
          // The service reports it and tries again.
        }
        now = now.add(const Duration(seconds: 20));
      }
    }

    int looksFor(LocationAccuracy accuracy) =>
        looks.where((look) => look == accuracy).length;

    test('an hour on the sofa hardly uses the satellites', () async {
      await run(const Duration(hours: 1));
      // Looking every time would be 180.
      expect(looksFor(LocationAccuracy.high), 4);
      expect(looksFor(LocationAccuracy.medium), 58);
      expect(sent, hasLength(60));
    });

    test('a walk is followed all the way', () async {
      await run(
        const Duration(minutes: 10),
        before: () => here = Fix(here.latitude + 0.0003, 69.2, accuracy: 8),
      );
      expect(sent, hasLength(30));
      expect(sent.last.latitude, here.latitude);
      expect(looksFor(LocationAccuracy.medium), 0);
    });

    test('leaving after a rest is noticed within a minute', () async {
      await run(const Duration(minutes: 10));
      expect(loop.isResting, isTrue);
      final looked = looksFor(LocationAccuracy.high);
      here = const Fix(41.302, 69.2, accuracy: 8);
      await run(const Duration(minutes: 1));
      expect(sent.last.latitude, 41.302);
      expect(looksFor(LocationAccuracy.high), greaterThan(looked));
      expect(loop.isResting, isFalse);
    });

    test('a guess by phone masts is never sent', () async {
      roughAccuracy = 1500;
      await run(const Duration(minutes: 10));
      expect(sent.map((fix) => fix.accuracy).toSet(), {8});
    });

    test('a lost message is tried again at the next step', () async {
      await run(const Duration(minutes: 5));
      final before = sent.length;
      offline = true;
      await run(const Duration(minutes: 1));
      expect(sent, hasLength(before));
      offline = false;
      await run(const Duration(seconds: 20));
      expect(sent, hasLength(before + 1));
    });

    test('a key sharing reads and sends the battery', () async {
      final sentBattery = <BatteryReading>[];
      final keyLoop = SharingLoop(
        now: () => now,
        canRest: true,
        find: (accuracy) async => here,
        readBattery: () async => const BatteryReading(64, true),
        send: (fix, isResting, battery) async => sentBattery.add(battery),
      );
      await keyLoop.step();
      expect(sentBattery.single.level, 64);
      expect(sentBattery.single.isCharging, isTrue);
    });
  });

  group('LocationController', () {
    late FakeFeed feed;
    late FakeSharing sharing;
    late DateTime now;
    late LocationController controller;

    setUp(() {
      feed = FakeFeed();
      sharing = FakeSharing();
      now = noon;
      controller = LocationController(
        feed: feed,
        sharing: sharing,
        userId: 'me',
        now: () => now,
      )..start();
      addTearDown(controller.dispose);
    });

    test('an old position is never called live', () async {
      feed.rows = [at('you', noon)];
      await controller.reload();
      expect(controller.isLive(controller.partner), isTrue);
      now = noon.add(const Duration(minutes: 3));
      expect(controller.isLive(controller.partner), isFalse);
    });

    test('a person disappears when their hour is over', () async {
      feed.rows = [
        at('you', noon, expiresAt: noon.add(const Duration(hours: 1))),
      ];
      await controller.reload();
      expect(controller.partner, isNotNull);
      now = noon.add(const Duration(hours: 1));
      expect(controller.partner, isNull);
    });

    test('a person who stops disappears at once', () async {
      feed.rows = [at('you', noon)];
      await controller.reload();
      feed.onStopped!('somebody else');
      expect(controller.partner, isNotNull);
      feed.onStopped!('you');
      expect(controller.partner, isNull);
    });

    test('a missed stop is noticed within a minute', () async {
      feed.rows = [at('you', noon)];
      await controller.reload();
      feed.rows = [];
      for (var i = 0; i < 3; i++) {
        controller.tick();
      }
      await pumpEventQueue();
      expect(controller.partner, isNull);
    });

    test('a refused start is explained and shares nothing', () async {
      sharing.failure = const LocationException(LocationProblem.denied);
      expect(await controller.share(languageCode: 'uz'), isFalse);
      expect(controller.isSharing, isFalse);
      expect(
        (controller.notice! as LocationException).problem,
        LocationProblem.denied,
      );
    });

    test('the last point can be removed after the service has died', () async {
      feed.rows = [at('me', noon)];
      await controller.reload();
      expect(controller.isRunning, isFalse);
      expect(controller.isSharing, isTrue);
      feed.rows = [];
      expect(await controller.stop(), isTrue);
      expect(controller.isSharing, isFalse);
      expect(sharing.calls, ['stop']);
    });

    test('hears the service end by itself', () async {
      await controller.share(languageCode: 'uz');
      expect(controller.isRunning, isTrue);
      sharing.running = false;
      sharing.problems.add(LocationProblem.expired);
      await pumpEventQueue();
      expect(controller.isRunning, isFalse);
      expect(
        (controller.notice! as LocationException).problem,
        LocationProblem.expired,
      );
    });

    test('does not listen in the background', () async {
      controller.pause();
      expect(feed.onMoved, isNull);
      controller.resume();
      expect(feed.onMoved, isNotNull);
    });
  });

  group('LocationScreen', () {
    late FakeFeed feed;
    late FakeSharing sharing;

    setUp(() {
      feed = FakeFeed();
      sharing = FakeSharing();
    });

    Future<void> open(
      WidgetTester tester, {
      String language = 'uz',
      bool shown = true,
    }) async {
      await tester.pumpWidget(
        testApp(
          language: language,
          TickerMode(
            enabled: shown,
            child: underTabBar(
              LocationScreen(
                client: SupabaseClient(
                  'http://localhost',
                  'key',
                  authOptions: const AuthClientOptions(autoRefreshToken: false),
                ),
                coupleId: 'couple',
                userId: 'me',
                userName: 'Mirodil',
                partnerName: 'Laylo',
                feed: feed,
                sharing: sharing,
                tiles: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('says what sharing means before it starts', (tester) async {
      useSmallPhone(tester, textScale: 1.3);
      await open(tester);
      expect(find.text('Ulashmayapti'), findsOneWidget);
      expect(find.textContaining('Laylo sizni 1 soat ko‘radi'), findsOneWidget);
      expect(sharing.calls, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shares, shows until when, and stops', (tester) async {
      useSmallPhone(tester, textScale: 1.3);
      final now = DateTime.now();
      final until = now.add(const Duration(hours: 1));
      sharing.onStart = () => feed.rows = [
        at('me', now, expiresAt: until),
        at('you', now, point: const LatLng(41.31, 69.2), expiresAt: until),
      ];
      await open(tester);
      await tester.tap(find.text('Joylashuvimni ulashish'));
      await tester.pumpAndSettle();
      expect(sharing.calls, ['start uz']);
      expect(find.text('Jonli, hozir'), findsNWidgets(2));
      expect(find.text('1.1 km'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Orangizda 1.1 km')), findsOneWidget);
      expect(find.bySemanticsLabel('Laylo. Jonli, hozir'), findsOneWidget);
      expect(find.bySemanticsLabel('Siz. Jonli, hozir'), findsOneWidget);
      expect(find.textContaining('gacha ko‘rinasiz'), findsOneWidget);
      expect(find.text('60 daqiqa qoldi'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Yana 1 soat'));
      await tester.pumpAndSettle();
      feed.rows = [];
      await tester.tap(find.text('To‘xtatish'));
      await tester.pumpAndSettle();
      expect(sharing.calls, ['start uz', 'extend', 'stop']);
      expect(find.text('Joylashuvimni ulashish'), findsOneWidget);
    });

    testWidgets('leads to the settings when the phone blocks it', (
      tester,
    ) async {
      sharing.failure = const LocationException(LocationProblem.gpsOff);
      await open(tester, language: 'en');
      await tester.tap(find.text('Share my location'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Location is off'), findsOneWidget);
      await tester.tap(find.text('Settings'));
      expect(sharing.calls, ['start en', 'settings gpsOff']);
    });

    testWidgets('two people in one place are not zero meters apart', (
      tester,
    ) async {
      feed.rows = [at('me', DateTime.now()), at('you', DateTime.now())];
      await open(tester);
      expect(find.text('Yonma-yon'), findsOneWidget);
      // Nobody knows where they are now.
      feed.onMoved!(
        at('you', DateTime.now().subtract(const Duration(minutes: 6))),
      );
      await tester.pumpAndSettle();
      expect(find.text('Yonma-yon'), findsNothing);
    });

    Offset pin(WidgetTester tester, String label) =>
        tester.getCenter(find.bySemanticsLabel(label));

    testWidgets('both people stay in view, and names OpenStreetMap', (
      tester,
    ) async {
      useSmallPhone(tester);
      final now = DateTime.now();
      feed.rows = [
        at('me', now),
        at('you', now, point: const LatLng(41.36, 69.28)),
      ];
      await open(tester);
      await tester.pumpAndSettle();
      final map = tester.getRect(find.byType(LocationMap));
      final top = tester.getRect(find.text('Laylo')).bottom;
      final card = tester.getRect(find.byType(SingleChildScrollView));
      Rect free() => Rect.fromLTRB(map.left, top, map.right, card.top);
      // The map goes on under the card and the bar, the rest stays above them.
      expect(map.bottom, 640);
      expect(
        card.bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(GlassTabBar)).top),
      );
      for (final above in [
        find.byType(MapCredit),
        find.byTooltip('Mening joyim'),
      ]) {
        expect(tester.getRect(above).bottom, lessThan(card.top));
      }
      const laylo = 'Laylo. Jonli, hozir';
      expect(free().contains(pin(tester, laylo)), isTrue);
      expect(free().contains(pin(tester, 'Siz. Jonli, hozir')), isTrue);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);

      feed.onMoved!(at('you', now, point: const LatLng(41.5, 69.5)));
      await tester.pumpAndSettle();
      expect(free().contains(pin(tester, laylo)), isTrue);
    });

    testWidgets('a map moved by hand is left alone until the button', (
      tester,
    ) async {
      useSmallPhone(tester);
      final now = DateTime.now();
      feed.rows = [at('you', now)];
      await open(tester);
      await tester.pumpAndSettle();
      const laylo = 'Laylo. Jonli, hozir';
      final start = pin(tester, laylo);
      expect(find.byTooltip('Joylashuvga qaytish'), findsNothing);
      await tester.dragFrom(
        tester.getRect(find.byType(LocationMap)).centerLeft +
            const Offset(20, 60),
        const Offset(60, 40),
      );
      await tester.pumpAndSettle();
      final dragged = pin(tester, laylo);
      expect((dragged - start).distance, greaterThan(20));

      feed.onMoved!(at('you', now, point: const LatLng(41.3001, 69.2)));
      await tester.pumpAndSettle();
      expect((pin(tester, laylo) - dragged).distance, lessThan(20));

      await tester.tap(find.byTooltip('Joylashuvga qaytish'));
      await tester.pumpAndSettle();
      expect((pin(tester, laylo) - start).distance, lessThan(25));
      expect(find.byTooltip('Joylashuvga qaytish'), findsNothing);
    });

    testWidgets('a tapped person is followed until the map is moved', (
      tester,
    ) async {
      useSmallPhone(tester);
      final now = DateTime.now();
      feed.rows = [
        at('me', now),
        at('you', now, point: const LatLng(41.36, 69.28)),
      ];
      await open(tester);
      await tester.pumpAndSettle();
      const laylo = 'Laylo. Jonli, hozir';
      await tester.tap(find.text('Laylo'));
      await tester.pumpAndSettle();
      final middle = pin(tester, laylo);

      feed.onMoved!(at('you', now, point: const LatLng(41.363, 69.284)));
      await tester.pumpAndSettle();
      expect((pin(tester, laylo) - middle).distance, lessThan(3));

      await tester.tap(find.byTooltip('Yaqinlashtirish'));
      await tester.pumpAndSettle();
      expect((pin(tester, laylo) - middle).distance, lessThan(3));

      await tester.dragFrom(
        tester.getRect(find.byType(LocationMap)).centerLeft +
            const Offset(20, 60),
        const Offset(60, 40),
      );
      await tester.pumpAndSettle();
      final dragged = pin(tester, laylo);
      feed.onMoved!(at('you', now, point: const LatLng(41.3631, 69.284)));
      await tester.pumpAndSettle();
      expect((pin(tester, laylo) - middle).distance, greaterThan(20));
      expect((pin(tester, laylo) - dragged).distance, lessThan(60));
    });

    testWidgets('finding me tells nobody', (tester) async {
      useSmallPhone(tester);
      final now = DateTime.now();
      feed.rows = [at('you', now, point: const LatLng(41.31, 69.2))];
      await open(tester);
      await tester.pumpAndSettle();
      expect(find.text('1.1 km'), findsNothing);
      await tester.tap(find.byTooltip('Mening joyim'));
      await tester.pumpAndSettle();
      expect(sharing.calls, ['where']);
      expect(
        find.bySemanticsLabel('Siz. Faqat sizga ko‘rinadi'),
        findsOneWidget,
      );
      expect(find.text('1.1 km'), findsOneWidget);
      expect(find.text('Joylashuvimni ulashish'), findsOneWidget);
      expect(find.textContaining('faqat o‘zingiz ko‘ryapsiz'), findsOneWidget);
    });

    testWidgets('says why it can not find me', (tester) async {
      sharing.failure = const LocationException(LocationProblem.gpsOff);
      await open(tester, language: 'en');
      await tester.tap(find.byTooltip('My place'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Location is off'), findsOneWidget);
    });

    testWidgets('a pin glides to its new place', (tester) async {
      useSmallPhone(tester);
      final now = DateTime.now();
      feed.rows = [at('you', now)];
      await open(tester);
      await tester.pumpAndSettle();
      const laylo = 'Laylo. Jonli, hozir';
      final start = pin(tester, laylo);
      feed.onMoved!(at('you', now, point: const LatLng(41.3004, 69.2)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      final halfway = pin(tester, laylo);
      await tester.pumpAndSettle();
      final end = pin(tester, laylo);
      expect(halfway.dy, lessThan(start.dy));
      expect(end.dy, lessThan(halfway.dy));
    });

    testWidgets('behind another tab it neither listens nor asks', (
      tester,
    ) async {
      await open(tester);
      expect(feed.onMoved, isNotNull);
      await open(tester, shown: false);
      expect(feed.onMoved, isNull);
      final loads = feed.loads;
      await tester.pump(const Duration(minutes: 5));
      expect(feed.loads, loads);
      await open(tester);
      expect(feed.onMoved, isNotNull);
      expect(feed.loads, loads + 1);
    });

    testWidgets('a failed load can be tried again', (tester) async {
      feed.error = Exception('boom');
      await open(tester);
      expect(find.textContaining('boom'), findsNothing);
      feed.error = null;
      await tester.tap(find.text('Qayta urinish'));
      await tester.pumpAndSettle();
      expect(find.text('Qayta urinish'), findsNothing);
    });
  });
}
