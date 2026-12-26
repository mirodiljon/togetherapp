import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:together/core/app_version.dart';
import 'package:together/core/features.dart';
import 'package:together/core/locale_controller.dart';
import 'package:together/core/theme/theme_controller.dart';
import 'package:together/features/settings/together_v3_settings.dart';

import '../../support/app.dart';

void main() {
  late ThemeController theme;
  late LocaleController locale;
  late FeaturesController features;
  late List<String> taps;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    theme = ThemeController();
    locale = LocaleController();
    features = FeaturesController();
    taps = [];
  });

  Widget screen({bool isPaired = true}) => testApp(
    SettingsV3Screen(
      themeController: theme,
      localeController: locale,
      features: features,
      isPaired: isPaired,
      onLocation: () => taps.add('location'),
      onPairing: () => taps.add('pair'),
      onDisconnect: () => taps.add('end'),
      onPassword: () => taps.add('password'),
      onAppLock: () => taps.add('lock'),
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

  testWidgets('the password can be changed from here', (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(screen());
    await tapText(tester, 'Parolni o‘zgartirish');
    expect(taps, ['password']);
  });

  testWidgets('a part can be switched off and is off at the next start', (
    tester,
  ) async {
    useSmallPhone(tester);
    await features.refresh(() async => {'daily_question'});
    await tester.pumpWidget(screen());
    expect(features.isActive(AppFeature.dailyQuestion), isTrue);

    await tester.scrollUntilVisible(
      find.text('Kun savoli'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    expect(features.isActive(AppFeature.dailyQuestion), isFalse);
    final next = FeaturesController();
    await next.initialize();
    expect(next.isOn(AppFeature.dailyQuestion), isFalse);
  });

  testWidgets('closed-app notifications wait for Android to allow them', (
    tester,
  ) async {
    useSmallPhone(tester);
    var allowed = false;
    const permission = MethodChannel('flutter_foreground_task/methods');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      permission,
      (call) async => allowed ? 0 : 1,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(permission, null));
    await features.refresh(() async => {'closed_notifications'});
    await tester.pumpWidget(screen());

    const title = 'Ilova yopiq paytda bildirishnoma';
    await tester.scrollUntilVisible(
      find.text(title),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final toggle = find.descendant(
      of: find.ancestor(
        of: find.text(title),
        matching: find.byType(MergeSemantics),
      ),
      matching: find.byType(Switch),
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(features.isActive(AppFeature.closedNotifications), isFalse);

    allowed = true;
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(features.isActive(AppFeature.closedNotifications), isTrue);
  });

  testWidgets('the photo on the widget has its own switch', (tester) async {
    useSmallPhone(tester);
    const phone = MethodChannel('together/phone');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(phone, (call) async => false);
    addTearDown(() => messenger.setMockMethodCallHandler(phone, null));
    await tester.pumpWidget(screen());

    await tapText(tester, 'Vidjetni bosh ekranga qo‘yish');
    // This phone can't ask the launcher, so the screen says how to do it.
    expect(find.textContaining('Vidjetlarni oching'), findsOneWidget);

    await features.setOn(AppFeature.homeWidgetPhoto, false);
    expect(features.isActive(AppFeature.homeWidget), isTrue);
    await features.setOn(AppFeature.homeWidget, false);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(screen());
    await tester.scrollUntilVisible(
      find.text('Bosh ekran vidjeti'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Vidjetda surat'), findsNothing);
  });

  testWidgets('a part the server lacks says so and cannot be switched', (
    tester,
  ) async {
    useSmallPhone(tester);
    await tester.pumpWidget(screen());
    // The caption shows under every server-gated part, so it is not unique;
    // scroll by hand until at least one is on screen.
    final scrollable = find.byType(Scrollable).first;
    final caption = find.text('Serverda hali yoqilmagan.');
    for (var i = 0; i < 40 && caption.evaluate().isEmpty; i++) {
      await tester.drag(scrollable, const Offset(0, -120));
      await tester.pump();
    }
    expect(caption, findsWidgets);
    expect(tester.widget<Switch>(find.byType(Switch).first).onChanged, isNull);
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
