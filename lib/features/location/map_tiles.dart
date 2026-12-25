import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../core/localization.dart';
import '../../core/supabase_config.dart';
import 'map_client.dart' if (dart.library.io) 'map_client_io.dart';

/// The picture of the map, from OpenStreetMap.
///
/// Its server is run by volunteers and free within limits: the app has to say
/// who it is, keep what it has downloaded, never load a region in advance and
/// name OpenStreetMap on the map ([MapCredit]).
class MapTiles extends StatefulWidget {
  const MapTiles({super.key});

  @override
  State<MapTiles> createState() => _MapTilesState();
}

class _MapTilesState extends State<MapTiles> {
  static const _cacheBytes = 100 * 1000 * 1000;
  static const _firstRetry = Duration(seconds: 10);
  static const _lastRetry = Duration(minutes: 5);

  final _client = mapClient();
  final _reset = StreamController<void>.broadcast();
  late final NetworkTileProvider _tiles = NetworkTileProvider(
    httpClient: _client,
    headers: {if (!kIsWeb) 'User-Agent': 'TogetherForTwo/1.0 (Flutter app)'},
    cachingProvider: kIsWeb
        ? null
        : BuiltInMapCachingProvider.getOrCreateInstance(
            maxCacheSize: _cacheBytes,
          ),
  );

  Timer? _retry;
  Duration _wait = _firstRetry;
  bool _failedSinceRetry = false;
  bool _isMissing = false;

  @override
  void dispose() {
    _retry?.cancel();
    unawaited(_reset.close());
    _client.close();
    super.dispose();
  }

  void _onError(TileImage tile, Object error, StackTrace? _) {
    _failedSinceRetry = true;
    if (_retry != null) return;
    if (kDebugMode) debugPrint('Map: $error');
    _retry = Timer(_wait, _tryAgain);
    // Called while the map is being laid out.
    scheduleMicrotask(() {
      if (mounted && !_isMissing) setState(() => _isMissing = true);
    });
  }

  /// Only what is on the screen is asked for again, less and less often.
  void _tryAgain() {
    _retry = null;
    if (!mounted) return;
    if (!_failedSinceRetry) {
      _wait = _firstRetry;
      setState(() => _isMissing = false);
      return;
    }
    _failedSinceRetry = false;
    _wait = Duration(
      seconds: math.min(_wait.inSeconds * 2, _lastRetry.inSeconds),
    );
    _reset.add(null);
    _retry = Timer(_wait, _tryAgain);
  }

  @override
  Widget build(BuildContext context) {
    final tiles = TileLayer(
      urlTemplate: mapTileUrl,
      tileProvider: _tiles,
      // Nothing outside the screen is loaded, to spare the person's data.
      panBuffer: 0,
      reset: _reset.stream,
      errorTileCallback: _onError,
    );
    final theme = Theme.of(context);
    return Stack(
      children: [
        if (theme.brightness == Brightness.dark)
          darkModeTilesContainerBuilder(context, tiles)
        else
          tiles,
        if (_isMissing)
          Align(
            alignment: Alignment.bottomLeft,
            child: _Chip(
              icon: Icons.cloud_off_rounded,
              text: tr(
                context,
                uz: 'Xarita yuklanmayapti',
                en: 'The map isn’t loading',
              ),
            ),
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.all(10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Flexible(child: Text(text, style: theme.textTheme.bodySmall)),
          ],
        ),
      ),
    );
  }
}
