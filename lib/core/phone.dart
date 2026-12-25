import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('together/phone');

/// What only Android itself can do. On anything else these calls do nothing.
abstract final class Phone {
  /// Two double beats, like a heart.
  static Future<void> heartbeat() => _call('heartbeat');

  static Future<T?> _call<T>(String method, [Object? arguments]) async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      debugPrint('Phone.$method: ${error.message}');
      return null;
    }
  }
}
