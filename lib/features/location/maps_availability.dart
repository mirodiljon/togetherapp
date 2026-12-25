import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/supabase_config.dart';

const _channel = MethodChannel('together/build');

/// Whether this build carries a Google Maps key. Without one the map is only a
/// grey area.
Future<bool> hasMapsKey() async {
  if (googleMapsApiKey.isNotEmpty) return true;
  if (kIsWeb) return false;
  try {
    return await _channel.invokeMethod<bool>('hasMapsKey') ?? false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}
