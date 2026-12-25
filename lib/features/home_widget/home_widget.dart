import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/localization.dart';
import '../../core/phone.dart';

/// What the home screen widget shows.
@immutable
class HomeWidgetPlan {
  const HomeWidgetPlan({
    required this.coupleId,
    required this.since,
    required this.showPhoto,
    required this.languageCode,
  });

  final String coupleId;

  /// The first day together.
  final DateTime since;
  final bool showPhoto;
  final String languageCode;
}

abstract interface class HomeWidgetApi {
  /// The newest memory's file, or null when there is none.
  Future<String?> latestPhoto(String coupleId);
  Future<Uint8List> download(String path);
}

/// Keeps the widget on the home screen up to date while the app is in use.
///
/// Android draws it and counts the days, in `CoupleWidget.kt`.
class HomeWidgetUpdater {
  HomeWidgetUpdater(this._api);

  final HomeWidgetApi _api;
  Future<void> _work = Future.value();
  Map<String, String>? _shown;
  bool _isOff = false;
  HomeWidgetPlan? _newest;

  /// Follows a new plan. Null leaves nothing about the pair on the widget.
  Future<void> update(HomeWidgetPlan? plan) {
    _newest = plan;
    return _work = _work.then((_) => _apply(plan)).catchError((Object error) {
      // The widget keeps what it has, and the next start tries again.
      if (kDebugMode) debugPrint('Home widget: $error');
    });
  }

  Future<void> _apply(HomeWidgetPlan? plan) async {
    // Several can come at once when the app opens. The last one is enough.
    if (!identical(plan, _newest)) return;
    if (plan == null) {
      if (_isOff) return;
      _isOff = true;
      _shown = null;
      return forget();
    }
    _isOff = false;
    final words = _words(plan);
    if (!mapEquals(words, _shown)) {
      _shown = words;
      await Phone.showWidget(words);
    }

    final state = await Phone.widgetState();
    // Nobody looks at it: then no picture is downloaded for it either.
    if (state == null || !state.isPlaced) return;
    final path = plan.showPhoto ? await _api.latestPhoto(plan.coupleId) : null;
    if (path == state.photo) return;
    if (path == null) return Phone.showWidgetPhoto(null);
    final image = await _shrink(await _api.download(path));
    try {
      final pixels = await image.toByteData();
      if (pixels == null) return;
      await Phone.showWidgetPhoto((
        name: path,
        width: image.width,
        height: image.height,
        rgba: pixels.buffer.asUint8List(),
      ));
    } finally {
      image.dispose();
    }
  }

  static Map<String, String> _words(HomeWidgetPlan plan) {
    String two(int number) => '$number'.padLeft(2, '0');
    final since = plan.since;
    return {
      'since': '${since.year}-${two(since.month)}-${two(since.day)}',
      'day': trForLanguage(
        plan.languageCode,
        uz: 'kun birga',
        en: 'day together',
      ),
      'days': trForLanguage(
        plan.languageCode,
        uz: 'kun birga',
        en: 'days together',
      ),
    };
  }

  /// Flutter turns the picture the right way up and makes it small.
  static Future<ui.Image> _shrink(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(bytes),
      getTargetSize: (width, height) {
        final scale = math.min(
          1.0,
          math.min(
            480 / math.min(width, height),
            960 / math.max(width, height),
          ),
        );
        return ui.TargetImageSize(
          width: math.max(1, (width * scale).round()),
          height: math.max(1, (height * scale).round()),
        );
      },
    );
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  /// Also for a sign-out that the server ended.
  static Future<void> forget() => Phone.clearWidget();
}

class SupabaseHomeWidgetApi implements HomeWidgetApi {
  const SupabaseHomeWidgetApi(this._client);

  final SupabaseClient _client;

  @override
  Future<String?> latestPhoto(String coupleId) async {
    // The same order as in the memories themselves.
    final row = await _client
        .from('memories')
        .select('image_url')
        .eq('couple_id', coupleId)
        .order('memory_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    final path = row?['image_url'] as String?;
    return path == null || path.isEmpty ? null : path;
  }

  @override
  Future<Uint8List> download(String path) =>
      _client.storage.from('memories').download(path);
}
