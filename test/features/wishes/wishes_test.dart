import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/wishes/wish.dart';
import 'package:together/features/wishes/wishes_screen.dart';

import '../../support/app.dart';
import '../../support/fake_couple_list.dart';

void main() {
  late FakeCoupleListApi<Wish> api;
  late WishesController controller;

  Map<String, dynamic> row(
    String id,
    String title, {
    String created = '2026-12-01T10:00:00Z',
    String? done,
  }) => {'id': id, 'title': title, 'created_at': created, 'done_at': done};

  setUp(() {
    api = FakeCoupleListApi(Wish.fromRow);
    controller = WishesController(api);
  });

  test('open wishes come first, the newest of each kind on top', () {
    final sorted = Wish.sorted([
      Wish.fromRow(row('1', 'eski')),
      Wish.fromRow(row('2', 'oldin bajarilgan', done: '2026-12-02T10:00:00Z')),
      Wish.fromRow(row('3', 'yangi', created: '2026-12-05T10:00:00Z')),
      Wish.fromRow(row('4', 'hozir bajarilgan', done: '2026-12-09T10:00:00Z')),
    ]);
    expect(sorted.map((wish) => wish.title), [
      'yangi',
      'eski',
      'hozir bajarilgan',
      'oldin bajarilgan',
    ]);
  });

  testWidgets('adding, changing and deleting a wish', (tester) async {
    useSmallPhone(tester);
    controller.start();
    await tester.pumpWidget(testApp(WishesScreen(controller: controller)));
    await tester.pumpAndSettle();
    expect(find.text('Hali orzu yo‘q'), findsOneWidget);

    await tester.tap(find.text('Orzu qo‘shish'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saqlash'));
    await tester.pumpAndSettle();
    expect(api.rows, isEmpty, reason: 'there are no words yet');
    await tester.enterText(find.byType(TextField), '  Dengizni ko‘rish ');
    await tester.pumpAndSettle();

    api.fail = true;
    await tester.tap(find.text('Saqlash'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget, reason: 'nothing is lost');
    api.fail = false;
    await tester.tap(find.text('Saqlash'));
    await tester.pumpAndSettle();
    expect(api.rows.values.single['title'], 'Dengizni ko‘rish');

    await tester.tap(find.text('Dengizni ko‘rish'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Tog‘ga chiqish');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saqlash'));
    await tester.pumpAndSettle();
    expect(find.text('Tog‘ga chiqish'), findsOneWidget);

    await tester.tap(find.text('Tog‘ga chiqish'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('O‘chirish'));
    await tester.pumpAndSettle();
    expect(api.rows, hasLength(1), reason: 'the first tap only asks');
    await tester.tap(find.textContaining('O‘chirilsinmi?'));
    await tester.pumpAndSettle();
    expect(api.rows, isEmpty);
  });

  testWidgets('a tick reaches the server, and goes back when it fails', (
    tester,
  ) async {
    useSmallPhone(tester);
    api.rows['1'] = row('1', 'Samarqandga borish');
    controller.start();
    await tester.pumpWidget(testApp(WishesScreen(controller: controller)));
    await tester.pumpAndSettle();
    bool ticked() => tester.widget<Checkbox>(find.byType(Checkbox)).value!;

    api.fail = true;
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(ticked(), isFalse);
    expect(find.byType(SnackBar), findsOneWidget);

    api.fail = false;
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(api.rows['1']!['is_done'], isTrue);

    // The partner's phone hears of it with the server's own time.
    api.partnerStores(
      row('1', 'Samarqandga borish', done: '2026-12-26T10:00:00Z'),
    );
    await tester.pumpAndSettle();
    expect(ticked(), isTrue);
    expect(find.text('Amalga oshdi · 26.12.2026'), findsOneWidget);
  });

  testWidgets('the card counts what came true', (tester) async {
    controller.start();
    var opened = 0;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: WishesCard(controller: controller, onOpen: () => opened++),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('yozing'), findsOneWidget);
    api
      ..partnerStores(row('1', 'a'))
      ..partnerStores(row('2', 'b'));
    await tester.pumpAndSettle();
    expect(find.text('2 ta orzu'), findsOneWidget);
    api.partnerStores(row('2', 'b', done: '2026-12-26T10:00:00Z'));
    await tester.pumpAndSettle();
    expect(find.text('2 ta orzudan 1 tasi amalga oshdi'), findsOneWidget);
    await tester.tap(find.byType(WishesCard));
    expect(opened, 1);
  });

  for (final language in ['uz', 'en']) {
    testWidgets('fits a small phone with large text ($language)', (
      tester,
    ) async {
      useSmallPhone(tester, textScale: 1.6);
      api.rows['1'] = row(
        '1',
        'Yozda Samarqand, Buxoro va Xivani birga aylanib chiqish',
        done: '2026-12-26T10:00:00Z',
      );
      controller.start();
      await tester.pumpWidget(
        testApp(
          WishesScreen(controller: controller),
          language: language,
          dark: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.textContaining('Samarqand'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
