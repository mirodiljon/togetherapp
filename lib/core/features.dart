import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The parts a person can switch off in Settings.
///
/// A switch belongs to one phone. It deletes nothing, so switching a part on
/// again brings back everything that was in it.
enum AppFeature {
  dailyQuestion('daily_question'),
  importantDates('important_dates'),
  thinkingOfYou('thinking_of_you'),
  closedNotifications(
    'closed_notifications',
    onByDefault: false,
    needsPhone: true,
  ),
  homeWidget(null, needsPhone: true),

  /// The picture on that widget has a switch of its own: anyone who holds the
  /// phone can see it.
  homeWidgetPhoto(null, needsPhone: true),
  voiceMessages('voice_messages'),
  wishList('wish_list'),

  /// Tells me when my partner reaches a place I set. The watch runs on this
  /// phone while the app is open, so it needs no server part.
  arrivalNotice(null, needsPhone: true),

  /// Audio calls between the two phones. The sound goes straight between them
  /// and the setup rides on Realtime, so it needs no server table; it does
  /// need the microphone, so it is a phone-only part.
  audioCall(null, needsPhone: true),

  /// Stories: a photo or a few words for my partner, gone after a day. Hidden
  /// until the server has its table.
  stories('stories'),

  /// The bar at the bottom looks like glass. Without it the bar is plain.
  glassBar(null, needsPhone: true);

  const AppFeature(
    this.serverName, {
    this.onByDefault = true,
    this.needsPhone = false,
  });

  /// What the server calls it. Null when the part works without the server.
  final String? serverName;
  final bool onByDefault;

  /// Android does it, a browser can't.
  final bool needsPhone;

  bool get fitsHere => !kIsWeb || !needsPhone;
}

/// Returns what the server can do, or null when it doesn't say. That is how a
/// server without the newer tables answers.
typedef LoadServerFeatures = Future<Set<String>?> Function();

/// Which optional parts this phone shows.
class FeaturesController extends ChangeNotifier {
  static const _switchPrefix = 'feature_';
  static const _serverKey = 'server_features';

  final Map<AppFeature, bool> _switches = {};
  Set<String> _server = const {};
  bool _disposed = false;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    for (final feature in AppFeature.values) {
      final stored = prefs.getBool('$_switchPrefix${feature.name}');
      if (stored != null) _switches[feature] = stored;
    }
    _server = prefs.getStringList(_serverKey)?.toSet() ?? const {};
    _notify();
  }

  /// The position of the switch in Settings.
  bool isOn(AppFeature feature) => _switches[feature] ?? feature.onByDefault;

  /// Whether the person has ever touched the switch.
  bool isChosen(AppFeature feature) => _switches.containsKey(feature);

  /// Whether the server has the tables for it yet.
  bool isAvailable(AppFeature feature) {
    if (!feature.fitsHere) return false;
    final name = feature.serverName;
    return name == null || _server.contains(name);
  }

  /// Shown and working: switched on, and the server can do it.
  bool isActive(AppFeature feature) => isOn(feature) && isAvailable(feature);

  /// Whether the server advertises a capability that has no on/off switch,
  /// such as sharing a location without a time limit.
  bool serverHas(String name) => _server.contains(name);

  Future<void> setOn(AppFeature feature, bool value) async {
    if (_switches[feature] == value) return;
    _switches[feature] = value;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_switchPrefix${feature.name}', value);
  }

  /// Asks the server once. The last answer stays in use without a network.
  Future<void> refresh(LoadServerFeatures load) async {
    final Set<String> found;
    try {
      found = await load() ?? const {};
    } catch (error) {
      if (kDebugMode) debugPrint('Features: $error');
      return;
    }
    if (setEquals(found, _server)) return;
    _server = found;
    _notify();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_serverKey, found.toList()..sort());
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

LoadServerFeatures supabaseFeatures(SupabaseClient client) => () async {
  try {
    final names = await client.rpc<List<dynamic>>('get_server_features');
    return names.map((name) => '$name').toSet();
  } on PostgrestException catch (error) {
    // The function itself is missing: an older server.
    if (error.code == 'PGRST202' || error.code == '42883') return null;
    rethrow;
  }
};
