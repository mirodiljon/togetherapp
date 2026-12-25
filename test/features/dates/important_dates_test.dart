import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/dates/dates_screen.dart';
import 'package:together/features/dates/important_date.dart';

import '../../support/app.dart';
import '../../support/fake_couple_list.dart';

ImportantDate day(
  DateTime date, {
  bool repeats = true,
  DateKind kind = DateKind.birthday,
  String title = 'Kun',
}) => ImportantDate(
  id: '$title$date',
  title: title,
  kind: kind,
  date: date,
  repeats: repeats,
);

void main() {
  final now = DateTime(2026, 12, 26, 23, 30);

  group('counting', () {
    test('today, tomorrow and next year', () {
      expect(day(DateTime(2000, 12, 26)).daysLeft(now), 0);
      expect(day(DateTime(2000, 12, 27)).daysLeft(now), 1);
      expect(day(DateTime(2000, 12, 25)).daysLeft(now), 364);
      expect(day(DateTime(2000, 1, 1)).next(now), DateTime(2027));
    });

    test('says how old, but not on the day itself it began', () {
      expect(day(DateTime(2000, 12, 27)).yearsOn(now), 26);
      expect(day(DateTime(2000, 1, 5)).yearsOn(now), 27);
      expect(day(DateTime(2026, 12, 30)).yearsOn(now), isNull);
      expect(day(DateTime(2000, 1, 5), repeats: false).yearsOn(now), isNull);
    });

    test('February 29 is kept on February 28', () {
      final leap = day(DateTime(2000, 2, 29));
      expect(leap.next(now), DateTime(2027, 2, 28));
      expect(leap.next(DateTime(2027, 2, 28)), DateTime(2027, 2, 28));
      expect(leap.next(DateTime(2027, 3, 1)), DateTime(2028, 2, 29));
      expect(leap.next(DateTime(2028, 2, 28)), DateTime(2028, 2, 29));
    });

    test('a single day is over after it', () {
      final trip = day(DateTime(2026, 12, 24), repeats: false);
      expect(trip.next(now), isNull);
      expect(trip.daysLeft(now), -2);
      final soon = day(DateTime(2026, 12, 26), repeats: false);
      expect(soon.next(now), DateTime(2026, 12, 26));
    });

    test('the nearest comes first, what is over comes last', () {
      final sorted = ImportantDate.sorted([
        day(DateTime(2020, 5, 1), repeats: false, title: 'eski'),
        day(DateTime(2026, 12, 20), repeats: false, title: 'o‘tgan'),
        day(DateTime(1999, 12, 20), title: 'kelasi yil'),
        day(DateTime(1999, 12, 28), title: 'yaqin'),
      ], now);
      expect(sorted.map((d) => d.title), [
        'yaqin',
        'kelasi yil',
        'o‘tgan',
        'eski',
      ]);
    });
  });

  group('the shared list', () {
    late FakeCoupleListApi<ImportantDate> api;
    late DatesController controller;

    setUp(() {
      api = FakeCoupleListApi(ImportantDate.fromRow);
      controller = DatesController(api);
    });

    Map<String, dynamic> row(String id, String title, String date) => {
      'id': id,
      'title': title,
      'kind': 'birthday',
      'event_date': date,
      'repeats_yearly': true,
    };

    test('follows what the partner does, and stops when closed', () async {
      controller.start();
      await pumpEventQueue();
      expect(controller.isLoaded, isTrue);
      api.partnerStores(row('1', 'Laylo', '2001-03-04'));
      expect(controller.items.single.title, 'Laylo');
      api.partnerDeletes('1');
      expect(controller.items, isEmpty);
      controller.dispose();
      expect(api.listeners, 0);
    });

    test('keeps what is on screen when a reload fails', () async {
      api.rows['1'] = row('1', 'Laylo', '2001-03-04');
      controller.start();
      await pumpEventQueue();
      api.fail = true;
      await controller.reload();
      expect(controller.items, hasLength(1));
      expect(controller.error, isNotNull);
    });

    testWidgets('adding, changing and deleting a date', (tester) async {
      useSmallPhone(tester);
      controller.start();
      await tester.pumpWidget(
        testApp(DatesScreen(controller: controller, now: () => now)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hali sana yo‘q'), findsOneWidget);

      await tester.tap(find.text('Sana qo‘shish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Boshqa'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Sayohat');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Har yili'));
      await tester.tap(find.text('Saqlash'));
      await tester.pumpAndSettle();
      expect(api.rows, isEmpty, reason: 'there is no day yet');

      await tester.tap(find.text('Kuni'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saqlash'));
      await tester.pumpAndSettle();
      expect(api.rows.values.single['title'], 'Sayohat');
      expect(api.rows.values.single['repeats_yearly'], isFalse);
      expect(find.text('Sayohat'), findsOneWidget);

      await tester.tap(find.text('Sayohat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yillik'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saqlash'));
      await tester.pumpAndSettle();
      expect(api.rows.values.single['kind'], 'anniversary');
      expect(api.rows.values.single['repeats_yearly'], isTrue);

      await tester.tap(find.text('Sayohat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('O‘chirish'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'O‘chirish'));
      await tester.pumpAndSettle();
      expect(api.rows, isEmpty);
      expect(find.text('Hali sana yo‘q'), findsOneWidget);
    });

    testWidgets('the card counts to the nearest day', (tester) async {
      api.rows['1'] = row('1', 'Laylo', '2001-12-28');
      api.rows['2'] = row('2', 'Aziz', '2000-06-01');
      controller.start();
      var opened = 0;
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: DatesCard(
              controller: controller,
              onOpen: () => opened++,
              now: () => now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Laylo'), findsOneWidget);
      expect(find.text('2 kun qoldi'), findsOneWidget);
      expect(find.text('28.12.2026 · 25 yosh'), findsOneWidget);
      expect(find.text('Aziz'), findsNothing);
      await tester.tap(find.byType(DatesCard));
      expect(opened, 1);
    });

    for (final language in ['uz', 'en']) {
      testWidgets('fits a small phone with large text ($language)', (
        tester,
      ) async {
        useSmallPhone(tester, textScale: 1.6);
        api.rows['1'] = row(
          '1',
          'Robiyaxon Abdurahmonova-Karimovaning tug‘ilgan kuni',
          '2001-11-28',
        );
        controller.start();
        await tester.pumpWidget(
          testApp(
            DatesScreen(controller: controller, now: () => now),
            language: language,
            dark: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.textContaining('Robiyaxon'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
