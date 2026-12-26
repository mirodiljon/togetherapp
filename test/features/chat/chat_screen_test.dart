import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/glass/glass_tab_bar.dart';
import 'package:together/features/chat/chat_widgets.dart';
import 'package:together/features/chat/together_v3_chat.dart';

import '../../support/app.dart';
import 'fake_chat_api.dart';
import 'fake_voice.dart';

Widget _alone(Widget chat) => chat;

void main() {
  late FakeChatApi api;
  late FakeVoiceRecorder recorder;
  late FakeVoiceOutput output;

  Widget screen({
    String language = 'uz',
    bool dark = false,
    bool voice = true,
    bool active = true,
    Widget Function(Widget chat) frame = _alone,
  }) => testApp(
    frame(
      TogetherV3Chat(
        isActive: active,
        onBack: () {},
        coupleId: 'couple',
        partnerId: 'partner',
        partnerName: 'Robiya',
        partnerAvatarUrl: '',
        partnerOnline: true,
        partnerOpenAt: ValueNotifier<DateTime?>(null),
        currentUserId: 'me',
        voiceEnabled: voice,
        api: api,
        recorder: recorder,
        output: output,
      ),
    ),
    language: language,
    dark: dark,
  );

  setUp(() {
    api = FakeChatApi();
    recorder = FakeVoiceRecorder();
    output = FakeVoiceOutput();
  });

  testWidgets('an empty chat explains itself', (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.text('Suhbatni boshlang'), findsOneWidget);
    expect(find.text('Onlayn'), findsOneWidget);
  });

  testWidgets('sends what was typed and clears the field', (tester) async {
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Salom');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(api.sent, ['Salom']);
    expect(find.text('Salom'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('messages go on under the writing row, the newest above it', (
    tester,
  ) async {
    useSmallPhone(tester);
    for (var i = 0; i < 40; i++) {
      api.store('Xabar $i', from: 'partner', minutesAgo: 40 - i);
    }
    await tester.pumpWidget(screen(frame: underTabBar));
    await tester.pumpAndSettle();
    double top(Type type) => tester.getRect(find.byType(type)).top;
    double newest() => tester.getRect(find.text('Xabar 39')).bottom;

    expect(tester.getRect(find.byType(ListView)).bottom, 640);
    expect(newest(), lessThan(top(ChatComposer)));
    expect(
      tester.getRect(find.byType(TextField)).bottom,
      lessThan(top(GlassTabBar)),
    );

    // The button that leads back to the newest message is not covered either.
    await tester.drag(find.byType(ListView), const Offset(0, 900));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Oxirgi xabar'));
    await tester.pumpAndSettle();
    expect(newest(), lessThan(top(ChatComposer)));

    tester.view.viewInsets = const FakeViewPadding(bottom: 500);
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byType(TextField)).bottom;
    expect(field, inInclusiveRange(640 - 250 - 20, 640 - 250));
    expect(newest(), lessThan(top(ChatComposer)));
  });

  testWidgets('a failed load offers another try', (tester) async {
    api.failPages = true;
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    api.failPages = false;
    api.store('Salom', from: 'partner');
    await tester.tap(find.text('Qayta urinish'));
    await tester.pumpAndSettle();
    expect(find.text('Salom'), findsOneWidget);
  });

  testWidgets('holding a message marks it important', (tester) async {
    api.store('Kalit gilam tagida', from: 'partner', minutesAgo: 30);
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Kalit gilam tagida'));
    await tester.pumpAndSettle();
    expect(find.text('Ikkalangizda ham o‘chirish'), findsNothing);
    await tester.tap(find.text('Muhim deb belgilash'));
    await tester.pumpAndSettle();
    expect(api.rows.single.isImportant, isTrue);
  });

  group('voice messages', () {
    /// The recording is timed by the clock of the phone.
    Future<void> speak(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Ovozli xabar yozish'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('are recorded and sent', (tester) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await speak(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('0:01'), findsOneWidget);
      await tester.tap(find.byTooltip('Yuborish'));
      await tester.pumpAndSettle();
      expect(api.sent, ['voice 1']);
      expect(find.byTooltip('Ovozli xabarni eshitish'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('can be thrown away', (tester) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await speak(tester);
      await tester.tap(find.byTooltip('Yozuvni o‘chirish'));
      await tester.pumpAndSettle();
      expect(recorder.calls, ['start', 'cancel']);
      expect(api.sent, isEmpty);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('stop when the chat is left and wait there', (tester) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await speak(tester);
      await tester.pumpWidget(screen(active: false));
      await tester.pumpAndSettle();
      expect(recorder.calls, ['start', 'stop']);
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(find.text('Yuborishga tayyor'), findsOneWidget);
    });

    testWidgets('need the microphone', (tester) async {
      recorder.isAllowed = false;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ovozli xabar yozish'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Mikrofonga ruxsat berilmagan'),
        findsOneWidget,
      );
      expect(find.text('Sozlamalar'), findsOneWidget);
    });

    testWidgets('play and pause in the bubble', (tester) async {
      api.storeVoice(from: 'partner', seconds: 65);
      await tester.pumpWidget(screen(voice: false));
      await tester.pumpAndSettle();
      expect(find.text('1:05'), findsOneWidget);
      await tester.tap(find.byTooltip('Ovozli xabarni eshitish'));
      await tester.pumpAndSettle();
      output.positions.add(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      expect(find.text('0:12'), findsOneWidget);
      await tester.tap(find.byTooltip('To‘xtatib turish'));
      await tester.pumpAndSettle();
      expect(output.calls.last, 'pause');
    });

    testWidgets('that can’t be fetched say so', (tester) async {
      api.storeVoice(from: 'partner');
      api.failDownloads = true;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ovozli xabarni eshitish'));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.byTooltip('Ovozli xabarni eshitish'), findsOneWidget);
    });

    testWidgets('have no microphone when switched off', (tester) async {
      await tester.pumpWidget(screen(voice: false));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Ovozli xabar yozish'), findsNothing);
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
    });

    testWidgets('give way to what is typed', (tester) async {
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Salom');
      await tester.pump();
      expect(find.byTooltip('Ovozli xabar yozish'), findsNothing);
      expect(find.byTooltip('Yuborish'), findsOneWidget);
    });

    for (final dark in [false, true]) {
      testWidgets('fit a small phone with large text (dark: $dark)', (
        tester,
      ) async {
        useSmallPhone(tester, textScale: 1.6);
        api.storeVoice(from: 'partner', minutesAgo: 2);
        api.storeVoice(from: 'me', minutesAgo: 1, read: true);
        await tester.pumpWidget(screen(dark: dark));
        await tester.pumpAndSettle();
        await speak(tester);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(screen(dark: dark, active: false));
        await tester.pumpAndSettle();
        expect(find.text('Yuborishga tayyor'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  for (final dark in [false, true]) {
    testWidgets('fits a small phone with large text (dark: $dark)', (
      tester,
    ) async {
      useSmallPhone(tester, textScale: 1.6);
      for (var i = 0; i < 30; i++) {
        api.store(
          i.isEven ? 'Qisqa' : 'Ancha uzun xabar ' * 12,
          from: i % 3 == 0 ? 'me' : 'partner',
          minutesAgo: i * 400,
          star: i % 5 == 0,
          read: i.isEven,
        );
      }
      await tester.pumpWidget(screen(dark: dark, language: 'en'));
      await tester.pumpAndSettle();
      await tester.fling(find.byType(ListView), const Offset(0, 900), 2000);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Newest message'), findsOneWidget);
    });
  }
}
