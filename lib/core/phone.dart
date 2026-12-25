import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('together/phone');

/// What only Android itself can do. On anything else these calls do nothing.
abstract final class Phone {
  /// Two double beats, like a heart.
  static Future<void> heartbeat() => _call('heartbeat');

  /// Leaves Android what it needs to tell about news while the app is closed.
  static Future<void> startClosedAppNews(String plan) =>
      _call('startClosedAppNews', plan);

  /// Ends that and takes away what is still shown.
  static Future<void> stopClosedAppNews() => _call('stopClosedAppNews');

  /// The kind of the notification that opened the app, told once. It also takes
  /// the shown notifications away.
  static Future<String?> takeOpened() => _call('takeOpened');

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
