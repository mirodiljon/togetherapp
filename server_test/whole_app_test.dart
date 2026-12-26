import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:together/core/supabase_config.dart';
import 'package:together/features/chat/supabase_chat_api.dart';
import 'package:together/features/daily_question/daily_question_controller.dart';
import 'package:together/features/diary/diary_controller.dart';
import 'package:together/features/wishes/wish.dart';
import 'package:together/main.dart' as app;

import 'support.dart';

/// Real time and a real network, unlike the other tests of the app.
class _RealBinding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

/// One person goes through the app itself, from the first page to a new pair,
/// while the partner answers through the same server.
/// See `supabase/README.md`.
void main() {
  refuseRealServers();
  if (supabaseUrl != serverUrl) {
    throw StateError('Point the app at the test server too, see the README.');
  }
  _RealBinding().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  HttpOverrides.global = null;

  const uz = Locale('uz');
  final aziz = Person('Aziz');
  final laylo = Person('Laylo');

  testWidgets('from the first page to a new pair', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.localesTestValue = const [uz];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    final links = _MailLinks(tester);
    final see = _Eyes(tester);
    await laylo.join();
    addTearDown(laylo.leave);

    await app.main();

    // A new account, confirmed with the link from the mail.
    await see.tap('Hisob yaratish');
    await see.write('Ismingiz', 'Aziz');
    await see.write('Email', aziz.email);
    await see.write('Parol', aziz.password);
    await see.tap('Hisob yaratish');
    await see.text('Emailingizga havola yubordik');
    links.open(await openMailLink(aziz.email));

    // The pair.
    await see.text('Faqat ikkingizning joyingiz');
    await see.tab(1);
    await see.tap('Juftni ulash');
    await see.tap('Kod yaratish', last: true);
    final code = await see.code();
    await laylo.pairing.sendRequest(code);
    await see.text('Laylo ulanmoqchi');
    await see.tap('Qabul qilish');
    await see.text('Endi ikkovingiz birgasiz!');
    final couple = (await laylo.session.loadPair())!.coupleId;
    final server = laylo.client;

    // Chat, both ways and live.
    await see.tab(1);
    final chat = SupabaseChatApi(server, coupleId: couple, userId: laylo.id);
    await see.type(find.byType(TextField), 'Yaxshimisan?');
    await see.press(find.byIcon(Icons.send_rounded));
    await waitFor(
      'the message on the server',
      () async =>
          (await chat.page(limit: 5)).any((m) => m.text == 'Yaxshimisan?'),
    );
    await chat.sendText('Zo‘r, o‘zing-chi?');
    await see.text('Zo‘r, o‘zing-chi?');

    // The parts that came later.
    await see.tab(0);
    await see.scrollTo('Kun savoli');
    await see.tap('Kun savoli');
    await see.type(find.byType(TextField), 'Yangi choy');
    await see.tap('Saqlash');
    final questions = SupabaseDailyQuestionApi(server);
    await waitFor(
      'the answer on the server',
      () async => (await questions.today())!.partnerAnswered,
    );
    await questions.answer((await questions.today())!.day, 'Qor yog‘di');
    await see.text('Qor yog‘di');
    await see.back();

    await see.scrollTo('Orzularimiz');
    await see.tap('Orzularimiz');
    await see.tap('Orzu qo‘shish');
    await see.type(find.byType(TextField), 'Samarqandga borish');
    await see.tap('Saqlash');
    final wishes = supabaseWishes(server, coupleId: couple, userId: laylo.id);
    late Wish wish;
    await waitFor('the wish on the server', () async {
      final all = await wishes.load();
      if (all.isNotEmpty) wish = all.single;
      return all.isNotEmpty;
    });
    await wishes.update(wish.id, {'is_done': true});
    await see.text('Amalga oshdi');
    await see.back();

    // The diary.
    await see.tab(3);
    await see.tap('Yozish', last: true);
    await see.type(find.byType(TextField), 'Bugun qor yog‘di.');
    await see.tap('Saqlash');
    final diary = SupabaseDiaryApi(server, coupleId: couple, userId: laylo.id);
    await waitFor(
      'the entry on the server',
      () async => (await diary.load(offset: 0, limit: 5)).isNotEmpty,
    );
    await see.text('Bugun qor yog‘di.');

    // A new password, then in again with it.
    await see.tab(0);
    await see.scrollTo('Til, ko‘rinish');
    await see.tap('Til, ko‘rinish');
    await see.scrollTo('Parolni o‘zgartirish');
    await see.tap('Parolni o‘zgartirish');
    const newPassword = 'yangi-uzun-parol-2';
    await see.type(find.byType(TextField), newPassword);
    await see.tap('Saqlash');
    await see.text('Yangi parol saqlandi.');
    await see.scrollTo('Hisobdan chiqish');
    await see.tap('Hisobdan chiqish');
    await see.tap('Chiqish', last: true);
    await see.tap('Kirish');
    await see.write('Email', aziz.email);
    await see.write('Parol', newPassword);
    await see.tap('Kirish');
    await see.text('Faqat ikkingizning joyingiz');

    // The end of the pair: both agree, each one leaves, and a new one opens.
    await see.press(find.byTooltip('Sozlamalar'));
    await see.scrollTo('Juftlikni uzish');
    await see.tap('Juftlikni uzish');
    await see.tap('So‘rov yuborish');
    await see.text('So‘rov yuborildi.');
    expect(await server.rpc<dynamic>('request_pair_disconnect'), true);
    await laylo.session.leaveEndedPair();
    // Nothing was pressed here: the next beat notices it.
    await see.text(
      'Eski juftlikni yopish',
      patience: const Duration(seconds: 40),
    );
    await see.tap('Eski juftlikni yopish');
    await see.tap('Yopish', last: true);
    await see.text('Kod yaratish');
    final fresh = await laylo.pairing.createCode();
    await see.write(null, fresh);
    await see.tap('So‘rov yuborish');
    await see.text('So‘rovingiz yuborilgan');
    await laylo.pairing.approve((await laylo.pairing.incoming()).single.id);
    await see.text('Endi ikkovingiz birgasiz!');
    expect((await laylo.session.loadPair())!.coupleId, isNot(couple));
  }, timeout: const Timeout(Duration(minutes: 3)));
}

/// What Android does when a link of the app is opened.
class _MailLinks {
  _MailLinks(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.llfbandit.app_links/messages'),
      (_) async => null,
    );
    messenger.setMockStreamHandler(
      const EventChannel('com.llfbandit.app_links/events'),
      MockStreamHandler.inline(
        onListen: (_, events) {
          _events = events;
        },
      ),
    );
  }

  MockStreamHandlerEventSink? _events;

  void open(Uri link) => _events!.success('$link');
}

/// Waits for what the person would see, then taps it.
class _Eyes {
  _Eyes(this.tester);

  final WidgetTester tester;

  Future<void> _wait(
    String what,
    bool Function() ready, {
    Duration patience = const Duration(seconds: 12),
  }) async {
    final end = DateTime.now().add(patience);
    while (!ready()) {
      final error = tester.takeException();
      if (error != null) fail('While waiting for $what: $error');
      if (DateTime.now().isAfter(end)) {
        final shown = [
          for (final text in tester.widgetList<RichText>(find.byType(RichText)))
            text.text.toPlainText(),
        ];
        fail('Waited in vain for $what. On the screen: $shown');
      }
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Finder _find(String text) => find.textContaining(text).hitTestable();

  Future<void> text(
    String text, {
    Duration patience = const Duration(seconds: 12),
  }) => _wait(
    '"$text"',
    () => _find(text).evaluate().isNotEmpty,
    patience: patience,
  );

  /// The code to give to the partner. The field below it shows an example.
  Future<String> code() async {
    final large = find.descendant(
      of: find.byType(FittedBox),
      matching: find.textContaining(RegExp(r'^[A-Z0-9]{6}$')),
    );
    await _wait('the code', () => large.evaluate().isNotEmpty);
    return tester.widget<Text>(large).data!;
  }

  /// Taps the first of [target], or the last one: the newest page is on top.
  Future<void> press(
    Finder target, {
    String what = 'a button',
    bool last = false,
  }) async {
    final shown = target.hitTestable();
    await _wait(what, () => shown.evaluate().isNotEmpty);
    // Pages slide in; a tap during that lands beside the button.
    await tester.pump(const Duration(milliseconds: 450));
    await _wait(what, () => shown.evaluate().isNotEmpty);
    await tester.tap(last ? shown.last : shown.first);
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> tap(String text, {bool last = false}) =>
      press(find.textContaining(text), what: '"$text"', last: last);

  /// Opens a page with the bar at the bottom.
  Future<void> tab(int index) =>
      press(find.byKey(ValueKey('tab-$index')), what: 'tab $index');

  Future<void> type(Finder field, String text) async {
    final shown = field.hitTestable();
    await _wait('a field', () => shown.evaluate().isNotEmpty);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(shown.last, text);
    await tester.pump();
  }

  Future<void> write(String? label, String text) => type(
    label == null
        ? find.byType(TextField)
        : find.widgetWithText(TextField, label),
    text,
  );

  /// Drags the page up until [text] stands clear of its lower edge.
  Future<void> scrollTo(String text) async {
    await tester.pump(const Duration(milliseconds: 450));
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    for (var i = 0; i < 20; i++) {
      final shown = _find(text).evaluate();
      if (shown.isNotEmpty &&
          tester.getCenter(_find(text).first).dy < size.height * 0.8) {
        return;
      }
      await tester.dragFrom(size.center(Offset.zero), const Offset(0, -200));
      await tester.pump(const Duration(milliseconds: 250));
    }
    fail('"$text" is nowhere on the page.');
  }

  Future<void> back() async {
    await tester.pump(const Duration(milliseconds: 300));
    await press(find.byType(BackButton), what: 'the way back');
    await tester.pump(const Duration(milliseconds: 500));
  }
}
