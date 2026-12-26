import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_version.dart';

/// How the glass is drawn, from the simplest to the best looking.
enum GlassQuality {
  /// An almost solid panel. It costs nothing extra.
  plain,

  /// What is behind the panel shows through blurred.
  frosted,

  /// The rim bends what is behind it, like a real piece of glass.
  liquid,
}

/// Chooses the best glass this phone can draw without stuttering.
///
/// It starts with the best one and watches how long the frames take. A phone
/// that can't keep up gets a simpler glass, and keeps it until the next
/// version of the app or until the person switches the glass off and on.
class GlassController extends ChangeNotifier {
  GlassController({bool? canBend, SchedulerBinding? scheduler})
    : _canBend = canBend ?? (!kIsWeb && ui.ImageFilter.isShaderFilterSupported),
      _scheduler = scheduler ?? SchedulerBinding.instance {
    _scheduler.addTimingsCallback(_onTimings);
  }

  static const _key = 'glass_quality';
  static const _asset = 'shaders/liquid_glass.frag';

  /// The first frames of a new look are slow on every phone.
  static const _warmUpFrames = 60;
  static const _windowFrames = 90;

  /// A frame that takes longer than this is late on a 60 Hz screen.
  static const _slowFrame = Duration(milliseconds: 16);

  /// The part of a window that may be slow.
  static const _slowPart = 0.3;

  final bool _canBend;
  final SchedulerBinding _scheduler;

  ui.FragmentProgram? _program;
  GlassQuality _best = GlassQuality.liquid;
  bool _enabled = true;
  bool _disposed = false;

  int _skip = _warmUpFrames;
  int _frames = 0;
  int _slow = 0;
  int _badWindows = 0;

  /// The lens itself. Null until it is loaded, or where it can't be drawn.
  ui.FragmentProgram? get program => _program;

  GlassQuality get quality {
    if (!_enabled) return GlassQuality.plain;
    if (_best == GlassQuality.liquid && _program == null) {
      return GlassQuality.frosted;
    }
    return _best;
  }

  /// Whether the glass is on the screen now. Slow frames of another page say
  /// nothing about it.
  bool watching = false;

  /// The switch in Settings. Switching it on gives the best glass a new try.
  bool get enabled => _enabled;
  set enabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    if (value) {
      _best = GlassQuality.liquid;
      _save();
    }
    _startOver();
    _notify();
  }

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_key)?.split('/');
    if (stored != null && stored.length == 2 && stored.first == appVersion) {
      _best = GlassQuality.values.asNameMap()[stored.last] ?? _best;
    }
    _notify();
    if (!_canBend) return;
    try {
      _program = await ui.FragmentProgram.fromAsset(_asset);
    } catch (error) {
      // The blurred panel stays.
      if (kDebugMode) debugPrint('Glass: $error');
      return;
    }
    _startOver();
    _notify();
  }

  void _onTimings(List<ui.FrameTiming> timings) {
    for (final timing in timings) {
      addFrame(timing.rasterDuration);
    }
  }

  /// Counts one drawn frame, and steps down when too many were slow.
  @visibleForTesting
  void addFrame(Duration raster) {
    if (!watching || quality == GlassQuality.plain) return;
    if (_skip > 0) {
      _skip--;
      return;
    }
    _frames++;
    if (raster > _slowFrame) _slow++;
    if (_frames < _windowFrames) return;

    final bad = _slow > _windowFrames * _slowPart;
    _frames = 0;
    _slow = 0;
    // One bad moment can come from anything: a large photo, a full memory.
    _badWindows = bad ? _badWindows + 1 : 0;
    if (_badWindows < 2) return;

    _best = GlassQuality.values[quality.index - 1];
    _startOver();
    _notify();
    _save();
  }

  void _startOver() {
    _skip = _warmUpFrames;
    _frames = 0;
    _slow = 0;
    _badWindows = 0;
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, '$appVersion/${_best.name}');
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _scheduler.removeTimingsCallback(_onTimings);
    super.dispose();
  }
}
