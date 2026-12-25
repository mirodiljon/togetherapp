import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/welcome_screen.dart';

void main() {
  group('WelcomeScreen', () {
    testWidgets('renders without MediaQuery crash in initState', (WidgetTester tester) async {
      // This test specifically verifies that WelcomeScreen.initState() does not
      // call MediaQuery.of(context), which previously caused:
      // "dependOnInheritedWidgetOfExactType<MediaQuery>() was called before
      // _WelcomeScreenState.initState() completed."
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('uz'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: const [Locale('uz'), Locale('en')],
          home: WelcomeScreen(
            onCreateAccount: () {},
            onLogIn: () {},
          ),
        ),
      );

      // Pump and settle to ensure initState completes without crash
      await tester.pumpAndSettle();

      // Verify welcome screen content renders
      expect(find.text('Together'), findsOneWidget);
      expect(find.text('Hisob yaratish'), findsOneWidget);
      expect(find.text('Kirish'), findsOneWidget);
    });

    testWidgets('shows create account and login buttons', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('uz'),
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: const [Locale('uz'), Locale('en')],
          home: WelcomeScreen(
            onCreateAccount: () {},
            onLogIn: () {},
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Hisob yaratish'), findsOneWidget);
      expect(find.text('Kirish'), findsOneWidget);
    });
  });
}
