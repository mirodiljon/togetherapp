import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('together/phone');

/// What only Android itself can do. On anything else these calls do nothing.
abstract final class Phone {
  /// Two double beats, like a heart.
  static Future<void> heartbeat() => _call('heartbeat');

  /// Keeps the screen on, for as long as something is recorded or played.
  static Future<void> keepAwake(bool awake) => _call('keepAwake', awake);

  /// Leaves Android what it needs to tell about news while the app is closed.
  static Future<void> startClosedAppNews(String plan) =>
      _call('startClosedAppNews', plan);

  /// Ends that and takes away what is still shown.
  static Future<void> stopClosedAppNews() => _call('stopClosedAppNews');

  /// The kind of the notification that opened the app, told once. It also takes
  /// the shown notifications away.
  static Future<String?> takeOpened() => _call('takeOpened');

  /// Leaves the home screen widget its first day and words.
  static Future<void> showWidget(Map<String, String> words) =>
      _call('showWidget', words);

  /// Null takes the picture off the widget.
  static Future<void> showWidgetPhoto(
    ({String name, int width, int height, Uint8List rgba})? photo,
  ) => _call('showWidgetPhoto', {
    'name': photo?.name,
    'width': photo?.width,
    'height': photo?.height,
    'rgba': photo?.rgba,
  });

  /// Whether the widget is on the home screen, and which picture it has.
  static Future<({bool isPlaced, String? photo})?> widgetState() async {
    final state = await _call<Map<Object?, Object?>>('widgetState');
    if (state == null) return null;
    return (
      isPlaced: state['placed'] == true,
      photo: state['photo'] as String?,
    );
  }

  /// Leaves nothing about the pair on the widget.
  static Future<void> clearWidget() => _call('clearWidget');

  /// Android asks the person whether to put the widget on the home screen.
  /// False when this phone can't ask that.
  static Future<bool> pinWidget() async =>
      await _call<bool>('pinWidget') ?? false;

  /// Android asks for the location "all the time". Since Android 11 that is a
  /// page of the phone's settings.
  static Future<void> askAlwaysLocation() => _call('askAlwaysLocation');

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
