import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'battery_reader.dart';
import 'shared_location.dart' show restingStaleAfter;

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
///
/// Sending costs battery too. A server that can be told that the phone lies
/// still hears from it only every five minutes during that time.
class SharingLoop {
  SharingLoop({
    required this._find,
    required this._send,
    this._canRest = false,
    this._readBattery,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Future<Fix> Function(LocationAccuracy accuracy) _find;
  final Future<void> Function(Fix fix, bool isResting, BatteryReading battery)
  _send;

  /// Reads the phone's battery for the partner to see, when it can.
  final Future<BatteryReading> Function()? _readBattery;

  /// Whether the server understands "it lies still".
  final bool _canRest;
  final DateTime Function() _now;

  /// Shorter than the two minutes after which a position counts as old, so one
  /// lost message doesn't end "live".
  static const _keepAlive = Duration(seconds: 55);

  /// The same for a phone that lies still: see [restingStaleAfter].
  static const _restingKeepAlive = Duration(minutes: 5);
  static const _moved = 15.0;
  static const _looksUntilRest = 3;

  Fix? _last;
  DateTime _lastSentAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastLookAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _still = 0;

  /// What the server was told last.
  bool _toldResting = false;

  bool get isResting => _still >= _looksUntilRest;

  /// Sends at the next step, whatever was sent before.
  void restart() {
    _last = null;
    _still = 0;
  }

  /// True when a position reached the server.
  Future<bool> step() async {
    final last = _last;
    final silence = _now().difference(_lastSentAt);
    final isDue = silence >= _keepAlive;
    if (last != null && isResting) {
      if (!isDue || _now().difference(_lastLookAt) < _keepAlive) return false;
      if (await _isStillAt(last)) {
        if (_toldResting && silence < _restingKeepAlive) {
          _lastLookAt = _now();
          return false;
        }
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
    final rests = _canRest && isResting;
    final battery = _canRest && _readBattery != null
        ? await _readBattery()
        : BatteryReading.unknown;
    await _send(fix, rests, battery).timeout(const Duration(seconds: 15));
    _toldResting = rests;
    _last = fix;
    _lastSentAt = _now();
  }
}
