import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'together_colors.dart';

enum ThemeModeOption { system, light, dark }

/// The accent the person picks for the app. The surfaces stay the same; only
/// the highlight colour (buttons, the glass bubble, links) changes.
enum AccentOption {
  lavanda(Color(0xFF8B78D6)),
  atirgul(Color(0xFFD58AA8)),
  dengiz(Color(0xFF5B8DEF)),
  ormon(Color(0xFF43B987)),
  quyosh(Color(0xFFEF9D4D)),
  marjon(Color(0xFFF2765B));

  const AccentOption(this.seed);

  final Color seed;
}

class ThemeController extends ChangeNotifier {
  static const String _prefsKey = 'theme_mode';
  // Older app versions stored only a light/dark switch under this key.
  static const String _legacyDarkModeKey = 'dark_mode';
  static const String _accentKey = 'accent_color';
  static const ThemeModeOption _default = ThemeModeOption.system;
  static const AccentOption _defaultAccent = AccentOption.lavanda;

  ThemeModeOption _mode = _default;
  AccentOption _accent = _defaultAccent;
  bool _initialized = false;

  ThemeModeOption get mode => _mode;
  AccentOption get accent => _accent;

  /// The seed colour for the current accent. [TogetherColors.primary] keeps the
  /// original lavender.
  Color get seedColor => _accent.seed;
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
    final accent = prefs.getString(_accentKey);
    if (accent != null) {
      _accent = AccentOption.values.asNameMap()[accent] ?? _defaultAccent;
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> setAccent(AccentOption accent) async {
    if (_accent == accent) return;
    _accent = accent;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accentKey, accent.name);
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
