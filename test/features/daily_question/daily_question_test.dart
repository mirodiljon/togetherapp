import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/daily_question/daily_question_controller.dart';
import 'package:together/features/daily_question/daily_question_screen.dart';

import '../../support/app.dart';

/// Keeps the server's rule: the partner's words only after the own answer.
class FakeDailyQuestionApi implements DailyQuestionApi {
  final Map<DateTime, String> mine = {};
  final Map<DateTime, String> theirs = {};
  DateTime day = DateTime(2026, 12, 26);
  bool fail = false;
  int historyCalls = 0;

  DailyQuestion view(DateTime day) => DailyQuestion(
    day: day,
    uz: 'Savol ${day.day}?',
    en: 'Question ${day.day}?',
    myAnswer: mine[day],
    partnerAnswered: theirs.containsKey(day),
    partnerAnswer: mine.containsKey(day) ? theirs[day] : null,
  );

  void _check() {
    if (fail) throw StateError('no network');
  }

  @override
  Future<DailyQuestion?> today() async {
    _check();
    return view(day);
  }

  @override
  Future<DailyQuestion> answer(DateTime day, String text) async {
    _check();
    if (mine.containsKey(day) && theirs.containsKey(day)) {
      throw StateError('Both answers are already open.');
    }
    mine[day] = text;
    return view(day);
  }

  @override
  Future<List<DailyQuestion>> history({
    DateTime? before,
    required int limit,
  }) async {
    historyCalls++;
    _check();
    final days =
        {
            ...mine.keys,
            ...theirs.keys,
          }.where((d) => d.isBefore(before ?? day)).toList()
          ..sort((a, b) => b.compareTo(a));
    return days.take(limit).map(view).toList();
  }
}

void main() {
  late FakeDailyQuestionApi api;
  late DailyQuestionController controller;

  setUp(() {
    api = FakeDailyQuestionApi();
    controller = DailyQuestionController(api, pageSize: 3);
  });

  test('reads what the server sends', () {
    final question = DailyQuestion.fromJson({
      'day': '2026-12-26',
      'uz': 'Savol?',
      'en': 'Question?',
      'my_answer': null,
      'partner_answered': true,
      'partner_answer': null,
    });
    expect(question.day, DateTime(2026, 12, 26));
    expect(question.isAnswered, isFalse);
    expect(question.partnerAnswered, isTrue);
    expect(question.isOpen, isFalse);
  });

  test('a failed reload keeps the question on screen', () async {
    await controller.reload();
    api.fail = true;
    await controller.reload();
    expect(controller.today, isNotNull);
    expect(controller.error, isNotNull);
  });

  test('the next day brings the next question', () async {
    await controller.reload();
    await controller.answer(controller.today!, '  Choy  ');
    expect(controller.today!.myAnswer, 'Choy');

    api.day = DateTime(2026, 12, 27);
    await controller.reload();
    expect(controller.today!.day.day, 27);
    expect(controller.today!.isAnswered, isFalse);
  });

  test('earlier questions load page by page, and only when opened', () async {
    for (var i = 1; i <= 7; i++) {
      api.mine[DateTime(2026, 12, i)] = 'Javob $i';
    }
    await controller.reload();
    expect(api.historyCalls, 0);

    controller.openHistory();
    await pumpEventQueue();
    expect(controller.history.map((q) => q.day.day), [7, 6, 5]);
    await controller.loadMore();
    await controller.loadMore();
    expect(controller.history.map((q) => q.day.day), [7, 6, 5, 4, 3, 2, 1]);
    expect(controller.hasMore, isFalse);
  });

  Widget screen() => testApp(
    DailyQuestionScreen(controller: controller, partnerName: 'Laylo'),
  );

  testWidgets('the partner’s answer opens only after the own one', (
    tester,
  ) async {
    useSmallPhone(tester);
    api.theirs[api.day] = 'Dengiz bo‘yi';
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.text('Dengiz bo‘yi'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Tog‘lar');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saqlash'));
    await tester.pumpAndSettle();
    expect(find.text('Tog‘lar'), findsOneWidget);
    expect(find.text('Dengiz bo‘yi'), findsOneWidget);
    // Both are open now, so neither can be changed.
    expect(find.byTooltip('Tahrirlash'), findsNothing);
  });

  testWidgets('an answer can be changed while the partner has not written', (
    tester,
  ) async {
    useSmallPhone(tester);
    api.mine[api.day] = 'Choy';
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.textContaining('hali javob bermadi'), findsOneWidget);

    await tester.tap(find.byTooltip('Tahrirlash'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Qahva');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saqlash'));
    await tester.pumpAndSettle();
    expect(api.mine[api.day], 'Qahva');
  });

  testWidgets('an answer that was not stored stays in the box', (tester) async {
    useSmallPhone(tester);
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Tog‘lar');
    await tester.pumpAndSettle();
    api.fail = true;
    await tester.tap(find.text('Saqlash'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Tog‘lar'), findsOneWidget);
    expect(find.text('Saqlash'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a missed day can still be answered', (tester) async {
    useSmallPhone(tester);
    api.mine[api.day] = 'Choy';
    api.theirs[DateTime(2026, 12, 20)] = 'Kecha yozdim';
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Javob yozish'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Kecha yozdim'), findsNothing);
    await tester.tap(find.text('Javob yozish'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Men ham');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Saqlash'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saqlash'));
    await tester.pumpAndSettle();
    expect(api.mine[DateTime(2026, 12, 20)], 'Men ham');
    expect(find.text('Kecha yozdim'), findsOneWidget);
  });

  testWidgets('the card says whose turn it is', (tester) async {
    Future<void> expectText(String text) async {
      await controller.reload();
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }

    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: DailyQuestionCard(
            controller: controller,
            partnerName: 'Laylo',
            onOpen: () {},
          ),
        ),
      ),
    );
    expect(find.text('Kun savoli'), findsNothing);
    await expectText('Javobingizni yozing');
    api.theirs[api.day] = 'x';
    await expectText('Laylo javob berdi, endi navbat sizda');
    api.mine[api.day] = 'y';
    await expectText('Ikkala javob ochildi, o‘qing');
    api.theirs.clear();
    await expectText('Laylo javobini kutyapsiz');
  });

  for (final language in ['uz', 'en']) {
    testWidgets('fits a small phone with large text ($language)', (
      tester,
    ) async {
      useSmallPhone(tester, textScale: 1.6);
      api.theirs[DateTime(2026, 12, 20)] = 'x';
      await tester.pumpWidget(
        testApp(
          DailyQuestionScreen(
            controller: controller,
            partnerName: 'Robiyaxon Abdurahmonova-Karimova',
          ),
          language: language,
          dark: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
