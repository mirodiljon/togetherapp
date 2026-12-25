import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/chat/together_v3_chat.dart';

import '../../support/app.dart';
import 'fake_chat_api.dart';

void main() {
  late FakeChatApi api;

  Widget screen({String language = 'uz', bool dark = false}) => testApp(
    TogetherV3Chat(
      isActive: true,
      onBack: () {},
      coupleId: 'couple',
      partnerId: 'partner',
      partnerName: 'Robiya',
      partnerAvatarUrl: '',
      partnerOnline: true,
      partnerOpenAt: ValueNotifier<DateTime?>(null),
      currentUserId: 'me',
      api: api,
    ),
    language: language,
    dark: dark,
  );

  setUp(() => api = FakeChatApi());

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
