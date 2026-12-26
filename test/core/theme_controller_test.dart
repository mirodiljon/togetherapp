import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:together/core/theme/theme_controller.dart';
import 'package:together/core/theme/together_colors.dart';

void main() {
  test('the accent defaults to the original lavender', () async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    await theme.initialize();
    expect(theme.accent, AccentOption.lavanda);
    expect(theme.seedColor, TogetherColors.primary);
  });

  test('a chosen accent is kept and comes back next time', () async {
    SharedPreferences.setMockInitialValues({});
    final theme = ThemeController();
    await theme.initialize();
    await theme.setAccent(AccentOption.dengiz);
    expect(theme.seedColor, AccentOption.dengiz.seed);

    final next = ThemeController();
    await next.initialize();
    expect(next.accent, AccentOption.dengiz);
  });

  test('an unknown saved accent falls back to the default', () async {
    SharedPreferences.setMockInitialValues({'accent_color': 'nosuchcolour'});
    final theme = ThemeController();
    await theme.initialize();
    expect(theme.accent, AccentOption.lavanda);
  });
}
