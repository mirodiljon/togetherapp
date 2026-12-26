import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/glass/glass_tab_bar.dart';
import 'package:together/core/theme/app_theme.dart';

/// [child] with the app's own theme and languages, on a small phone.
Widget testApp(Widget child, {String language = 'uz', bool dark = false}) {
  return MaterialApp(
    locale: Locale(language),
    supportedLocales: const [Locale('uz'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: dark ? TogetherTheme.dark() : TogetherTheme.light(),
    home: child,
  );
}

/// [page] the way the app shows it: it goes on under the bar with the tabs.
Widget underTabBar(Widget page) => Scaffold(
  extendBody: true,
  body: UnderGlassTabBar(child: page),
  bottomNavigationBar: GlassTabBar(
    selected: 0,
    onSelected: (_) {},
    tabs: const [
      GlassTab(
        icon: Icons.circle_outlined,
        selectedIcon: Icons.circle,
        label: 'Tab',
      ),
    ],
  ),
);

/// A small and cheap phone: 360 × 640 points.
void useSmallPhone(WidgetTester tester, {double textScale = 1}) {
  tester.view.physicalSize = const Size(720, 1280);
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

/// The smallest real picture: one grey point.
final tinyPhoto = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);
