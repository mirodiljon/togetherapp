import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ThemeModeOption { system, light, dark }

class ThemeController extends ChangeNotifier {
  static const String _prefsKey = 'theme_mode';
  // Older app versions stored only a light/dark switch under this key.
  static const String _legacyDarkModeKey = 'dark_mode';
  static const ThemeModeOption _default = ThemeModeOption.system;

  ThemeModeOption _mode = _default;
  bool _initialized = false;

  ThemeModeOption get mode => _mode;
  bool get isInitialized => _initialized;
  ThemeMode get materialThemeMode {
    switch (_mode) {
      case ThemeModeOption.light:
        return ThemeMode.light;
      case ThemeModeOption.dark:
        return ThemeMode.dark;
      case ThemeModeOption.system:
        return ThemeMode.system;
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_prefsKey);
    if (stored != null) {
      // asNameMap avoids a crash if an unknown value was saved.
      _mode = ThemeModeOption.values.asNameMap()[stored] ?? _default;
    } else {
      final legacyDark = prefs.getBool(_legacyDarkModeKey);
      if (legacyDark != null) {
        _mode = legacyDark ? ThemeModeOption.dark : ThemeModeOption.light;
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeModeOption mode) async {
    if (_mode == mode) return;
    _mode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, mode.name);
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    final next = switch (_mode) {
      ThemeModeOption.light => ThemeModeOption.dark,
      ThemeModeOption.dark => ThemeModeOption.system,
      ThemeModeOption.system => ThemeModeOption.light,
    };
    await setThemeMode(next);
  }

  bool get isDark => _mode == ThemeModeOption.dark;
  bool get isLight => _mode == ThemeModeOption.light;
  bool get isSystem => _mode == ThemeModeOption.system;
}
