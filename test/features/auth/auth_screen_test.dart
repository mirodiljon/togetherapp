import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;
import 'package:together/core/widgets/glass_button.dart';
import 'package:together/features/auth/auth_screen.dart';

import '../../support/app.dart';

class FakeAuthApi implements AuthApi {
  bool sessionAtOnce = true;
  Object? error;
  final List<String> calls = [];

  void _record(String call) {
    if (error != null) throw error!;
    calls.add(call);
  }

  @override
  Future<bool> signUp(String name, String email, String password) async {
    _record('up $name $email');
    return sessionAtOnce;
  }

  @override
  Future<void> signIn(String email, String password) async =>
      _record('in $email');

  @override
  Future<void> sendResetLink(String email) async => _record('reset $email');

  @override
  Future<void> changePassword(String password) async =>
      _record('change ${password.length}');
}

void main() {
  late FakeAuthApi api;
  setUp(() => api = FakeAuthApi());

  Future<void> open(
    WidgetTester tester, {
    bool register = false,
    String language = 'uz',
    double textScale = 1,
  }) async {
    useSmallPhone(tester, textScale: textScale);
    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) =>
                    AuthScreen(api: api, initialIsRegister: register),
              ),
            ),
            child: const Text('first page'),
          ),
        ),
        language: language,
      ),
    );
    await tester.tap(find.text('first page'));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, List<String> values) async {
    for (final (index, value) in values.indexed) {
      await tester.enterText(find.byType(EditableText).at(index), value);
    }
  }

  Future<void> press(WidgetTester tester, String text) async {
    final target = find.widgetWithText(GlassButton, text);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('signs in and goes back to the first page', (tester) async {
    await open(tester);
    await fill(tester, [' a@b.uz ', 'secret123']);
    await press(tester, 'Kirish');
    expect(api.calls, ['in a@b.uz']);
    expect(find.text('first page'), findsOneWidget);
  });

  testWidgets('empty and wrong fields never reach the server', (tester) async {
    await open(tester, register: true);
    await press(tester, 'Hisob yaratish');
    expect(api.calls, isEmpty);

    await fill(tester, ['Mirodil', 'not-an-address', 'short']);
    await press(tester, 'Hisob yaratish');
    expect(api.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an address to confirm keeps the person here with a note', (
    tester,
  ) async {
    api.sessionAtOnce = false;
    await open(tester, register: true);
    await fill(tester, ['Mirodil', 'a@b.uz', 'secret123']);
    await press(tester, 'Hisob yaratish');
    expect(api.calls, ['up Mirodil a@b.uz']);
    expect(find.textContaining('havola yubordik'), findsOneWidget);
    expect(find.text('Ismingiz'), findsNothing);
  });

  testWidgets('a wrong password is explained in plain words', (tester) async {
    api.error = const AuthException(
      'Invalid login credentials',
      code: 'invalid_credentials',
    );
    await open(tester);
    await fill(tester, ['a@b.uz', 'secret123']);
    await press(tester, 'Kirish');
    expect(find.textContaining('Invalid login'), findsNothing);
    expect(find.textContaining('AuthException'), findsNothing);
    expect(find.byType(AuthNotice), findsOneWidget);
    expect(find.text('first page'), findsNothing);
  });

  testWidgets('a reset link needs an address first', (tester) async {
    await open(tester);
    await tester.tap(find.text('Parolni unutdingizmi?'));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(find.text('Avval email manzilingizni yozing.'), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, 'a@b.uz');
    await tester.ensureVisible(find.text('Parolni unutdingizmi?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Parolni unutdingizmi?'));
    await tester.pumpAndSettle();
    expect(api.calls, ['reset a@b.uz']);
  });

  testWidgets('a new password is checked, then saved', (tester) async {
    useSmallPhone(tester);
    var done = false;
    await tester.pumpWidget(
      testApp(NewPasswordScreen(api: api, onDone: () => done = true)),
    );
    await fill(tester, ['short']);
    await tester.tap(find.byType(GlassButton).first);
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty);
    expect(done, isFalse);

    await fill(tester, ['secret123']);
    await tester.tap(find.byType(GlassButton).first);
    await tester.pump();
    expect(api.calls, ['change 9']);
    expect(done, isTrue);
  });

  testWidgets('works in English with large text', (tester) async {
    await open(tester, register: true, language: 'en', textScale: 1.6);
    expect(find.text('Create account'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
