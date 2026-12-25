import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:together/features/location/location_controller.dart';
import 'package:together/features/location/location_problem.dart';
import 'package:together/features/location/location_screen.dart';
import 'package:together/features/location/location_sharing_service.dart';
import 'package:together/features/location/shared_location.dart';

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

  @override
  Future<void> start({required String languageCode}) async {
    calls.add('start $languageCode');
    if (failure case final failure?) throw failure;
    running = true;
    onStart?.call();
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
  });

  test('standing still sends one update a minute, moving sends at once', () {
    const soon = Duration(seconds: 20);
    expect(shouldPublish(movedMeters: null, sinceLast: soon), isTrue);
    expect(shouldPublish(movedMeters: 3, sinceLast: soon), isFalse);
    expect(shouldPublish(movedMeters: 30, sinceLast: soon), isTrue);
    expect(
      shouldPublish(movedMeters: 3, sinceLast: const Duration(seconds: 60)),
      isTrue,
    );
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

  group('LocationScreen without a map key', () {
    late FakeFeed feed;
    late FakeSharing sharing;

    setUp(() {
      feed = FakeFeed();
      sharing = FakeSharing();
    });

    Future<void> open(WidgetTester tester, {String language = 'uz'}) async {
      await tester.pumpWidget(
        testApp(
          language: language,
          Scaffold(
            body: LocationScreen(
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
              hasMap: () async => false,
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
      expect(find.text('Ulashmayapti'), findsNWidgets(2));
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
      expect(find.text('Orangizda 1.1 km'), findsOneWidget);
      expect(find.textContaining('gacha ko‘rinadi'), findsOneWidget);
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
