import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:together/features/location/map_tiles.dart';

import '../../support/app.dart';

/// Refuses every tile, like a server that can't be reached.
class NoServer extends HttpOverrides {
  final asked = <Uri>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) => _NoClient(asked);
}

class _NoClient implements HttpClient {
  _NoClient(this.asked);

  final List<Uri> asked;

  @override
  int? maxConnectionsPerHost;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    expect(maxConnectionsPerHost, 2);
    asked.add(url);
    throw const SocketException('offline');
  }

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('says when the map does not load and tries again', (
    tester,
  ) async {
    useSmallPhone(tester);
    final cache = Directory.systemTemp.createTempSync('map');
    addTearDown(() => cache.deleteSync(recursive: true));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => cache.path,
    );
    final server = NoServer();
    await HttpOverrides.runWithHttpOverrides(() async {
      await tester.pumpWidget(
        testApp(
          FlutterMap(
            options: const MapOptions(
              initialCenter: LatLng(41.3, 69.2),
              initialZoom: 14,
            ),
            children: const [MapTiles()],
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await settle();
      expect(server.asked, isNotEmpty);
      expect(server.asked.first.host, 'tile.openstreetmap.org');
      expect(find.text('Xarita yuklanmayapti'), findsOneWidget);

      final before = server.asked.length;
      await tester.pump(const Duration(seconds: 10));
      await settle();
      expect(server.asked.length, greaterThan(before));
      await tester.pumpWidget(const SizedBox());
    }, server);
  });
}
