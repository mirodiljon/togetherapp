import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The app's language: Uzbek, English, or whatever the phone uses.
class LocaleController extends ChangeNotifier {
  static const _prefsKey = 'app_language';
  static const supported = [Locale('uz'), Locale('en')];

  Locale? _locale;

  /// `null` means "follow the phone".
  Locale? get locale => _locale;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_prefsKey);
    if (stored == null) return;
    _locale = supported.where((l) => l.languageCode == stored).firstOrNull;
    notifyListeners();
  }

  Future<void> setLocale(Locale? value) async {
    if (_locale == value) return;
    _locale = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove(_prefsKey);
    } else {
      await prefs.setString(_prefsKey, value.languageCode);
    }
  }

  /// Uzbek is the fallback: the app is made for Uzbek speakers first.
  static Locale resolve(List<Locale>? preferred, Iterable<Locale> _) {
    for (final locale in preferred ?? const <Locale>[]) {
      final match = supported
          .where((l) => l.languageCode == locale.languageCode)
          .firstOrNull;
      if (match != null) return match;
    }
    return supported.first;
  }
}
