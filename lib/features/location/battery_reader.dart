import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';

/// What the phone's battery reads, for the partner to see on the map.
@immutable
class BatteryReading {
  const BatteryReading(this.level, this.isCharging);

  /// 0..100, or null when the phone won't say.
  final int? level;
  final bool isCharging;

  static const unknown = BatteryReading(null, false);
}

/// Reads the battery once. The background part has no plugins on some phones,
/// and the web has none at all, so a failure just means "don't send it".
Future<BatteryReading> readBattery() async {
  try {
    final battery = Battery();
    final level = await battery.batteryLevel;
    if (level < 0 || level > 100) return BatteryReading.unknown;
    final state = await battery.batteryState;
    final charging =
        state == BatteryState.charging || state == BatteryState.full;
    return BatteryReading(level, charging);
  } catch (error) {
    if (kDebugMode) debugPrint('Battery: $error');
    return BatteryReading.unknown;
  }
}
