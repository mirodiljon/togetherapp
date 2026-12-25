import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:together/core/app_version.dart';
import 'package:together/core/locale_controller.dart';
import 'package:together/core/theme/theme_controller.dart';
import 'package:together/features/settings/together_v3_settings.dart';

import '../../support/app.dart';

void main() {
  late ThemeController theme;
  late LocaleController locale;
  late List<String> taps;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    theme = ThemeController();
    locale = LocaleController();
    taps = [];
  });

  Widget screen({bool isPaired = true}) => testApp(
    SettingsV3Screen(
      themeController: theme,
      localeController: locale,
      isPaired: isPaired,
      onLocation: () => taps.add('location'),
      onPairing: () => taps.add('pair'),
      onDisconnect: () => taps.add('end'),
      onSignOut: () => taps.add('sign out'),
    ),
  );

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(
      find.text(text),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('a chosen look is kept for the next start', (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(screen());

    await tapText(tester, 'Tungi');

    expect(theme.materialThemeMode, ThemeMode.dark);
    final next = ThemeController();
    await next.initialize();
    expect(next.materialThemeMode, ThemeMode.dark);
  });

  testWidgets('a chosen language is kept for the next start', (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(screen());

    await tapText(tester, 'English');

    expect(locale.locale?.languageCode, 'en');
    final next = LocaleController();
    await next.initialize();
    expect(next.locale?.languageCode, 'en');
  });

  testWidgets('a pair can be ended, and only a pair', (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(screen());
    await tapText(tester, 'Juftlikni uzish');
    expect(taps, ['end']);

    await tester.pumpWidget(screen(isPaired: false));
    await tester.pumpAndSettle();
    expect(find.text('Juftlikni uzish'), findsNothing);
    await tapText(tester, 'Juftingizni ulash');
    expect(taps, ['end', 'pair']);
  });

  testWidgets('shows which version is installed', (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(screen());

    await tester.scrollUntilVisible(
      find.text('Versiya $appVersion'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Versiya $appVersion'), findsOneWidget);
  });
}
