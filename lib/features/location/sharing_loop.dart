import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// A position as the phone found it.
@immutable
class Fix {
  const Fix(this.latitude, this.longitude, {this.accuracy = 0});

  final double latitude;
  final double longitude;

  /// How many metres it may be off.
  final double accuracy;

  double metersTo(Fix other) => Geolocator.distanceBetween(
    latitude,
    longitude,
    other.latitude,
    other.longitude,
  );
}

/// Decides, each time the service wakes up, whether to look for the position,
/// how hard, and whether it is worth sending.
///
/// Satellites are what costs battery. Once the phone has lain still for a
/// minute it looks only once a minute and only at Wi-Fi and phone masts, and
/// goes back to satellites when those say that it has moved.
class SharingLoop {
  SharingLoop({
    required this._find,
    required this._send,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Future<Fix> Function(LocationAccuracy accuracy) _find;
  final Future<void> Function(Fix fix) _send;
  final DateTime Function() _now;

  /// Shorter than the two minutes after which a position counts as old, so one
  /// lost message doesn't end "live".
  static const _keepAlive = Duration(seconds: 55);
  static const _moved = 15.0;
  static const _looksUntilRest = 3;

  Fix? _last;
  DateTime _lastSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _still = 0;

  bool get isResting => _still >= _looksUntilRest;

  /// Sends at the next step, whatever was sent before.
  void restart() {
    _last = null;
    _still = 0;
  }

  /// True when a position reached the server.
  Future<bool> step() async {
    final last = _last;
    final isDue = _now().difference(_lastSentAt) >= _keepAlive;
    if (last != null && isResting) {
      if (!isDue) return false;
      if (await _isStillAt(last)) {
        await _sendNow(last);
        return true;
      }
      _still = 0;
    }
    final fix = await _find(LocationAccuracy.high);
    if (last != null && fix.metersTo(last) < _moved) {
      _still++;
      if (!isDue) return false;
    } else {
      _still = 0;
    }
    await _sendNow(fix);
    return true;
  }

  /// A rough position is never sent. It only answers whether the precise one
  /// from before still holds, and one that is off by a whole district can't.
  Future<bool> _isStillAt(Fix last) async {
    try {
      final rough = await _find(LocationAccuracy.medium);
      return rough.accuracy <= 100 &&
          rough.metersTo(last) <= math.max(60, rough.accuracy);
    } on Exception {
      return false;
    }
  }

  Future<void> _sendNow(Fix fix) async {
    // On a weak connection a request can hang for minutes. A newer position is
    // worth more than waiting for it.
    await _send(fix).timeout(const Duration(seconds: 15));
    _last = fix;
    _lastSentAt = _now();
  }
}
