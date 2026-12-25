import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:together/core/features.dart';
import 'package:together/features/dates/important_date.dart';
import 'package:together/features/notifications/app_notifications_controller.dart';
import 'package:together/features/notifications/closed_app_news.dart';
import 'package:together/features/notifications/closed_news_card.dart';

import '../../support/app.dart';

const _phone = MethodChannel('together/phone');
const _permission = MethodChannel('flutter_foreground_task/methods');

class FakeClosedNewsApi implements ClosedNewsApi {
  final calls = <String>[];
  Object? fail;

  @override
  Future<String> register(List<String> kinds, String? key) async {
    if (fail case final error?) throw error;
    calls.add('register ${kinds.join(',')} ${key ?? 'new'}');
    return key ?? 'key-1';
  }

  @override
  Future<void> remove(String key) async {
    if (fail case final error?) throw error;
    calls.add('remove $key');
  }
}

ClosedNewsPlan plan({
  Set<AppNotificationKind> kinds = const {AppNotificationKind.message},
  String language = 'uz',
  List<ImportantDate> dates = const [],
}) => ClosedNewsPlan(
  userId: 'me',
  kinds: kinds,
  languageCode: language,
  dates: dates,
);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  late List<MethodCall> phone;
  late FakeClosedNewsApi api;
  late ClosedAppNews news;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    phone = [];
    api = FakeClosedNewsApi();
    news = ClosedAppNews(api);
    messenger.setMockMethodCallHandler(_phone, (call) async {
      phone.add(call);
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(_phone, null);
    messenger.setMockMethodCallHandler(_permission, null);
  });

  Map<String, dynamic> lastPlan() =>
      jsonDecode(phone.last.arguments as String) as Map<String, dynamic>;

  group('what Android is told', () {
    test('the key it got from the server, once', () async {
      await news.update(plan());
      await news.update(plan());
      expect(api.calls, ['register message new']);
      expect(phone.map((call) => call.method), ['startClosedAppNews']);
      expect(lastPlan()['check'], containsPair('key', 'key-1'));
    });

    test('a changed switch goes to the server with the same key', () async {
      await news.update(plan());
      await news.update(
        plan(kinds: {AppNotificationKind.message, AppNotificationKind.diary}),
      );
      expect(api.calls.last, 'register diary,message key-1');
    });

    test('the key is still known the next day', () async {
      await news.update(plan());
      await ClosedAppNews(api).update(plan());
      expect(api.calls.last, 'register message key-1');
    });

    test('without a network it keeps the reminders and tries again', () async {
      api.fail = Exception('offline');
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      await news.update(
        plan(
          dates: [
            ImportantDate(
              id: 'd',
              title: 'Yillik',
              kind: DateKind.anniversary,
              date: tomorrow,
              repeats: true,
            ),
          ],
        ),
      );
      expect(lastPlan()['check'], isNull);
      expect(lastPlan()['reminders'], isNotEmpty);

      api.fail = null;
      await news.update(plan());
      expect(lastPlan()['check'], isNotNull);
    });

    test('switching off forgets the phone here and on the server', () async {
      await news.update(plan());
      await news.update(null);
      await news.update(null);
      expect(api.calls.last, 'remove key-1');
      expect(phone.map((call) => call.method), [
        'startClosedAppNews',
        'stopClosedAppNews',
      ]);

      await news.update(plan());
      expect(api.calls.last, 'register message new');
    });

    test('a quick off and on ends switched on', () async {
      await news.update(plan());
      final off = news.update(null);
      final on = news.update(plan());
      await Future.wait([off, on]);
      expect(phone.last.method, 'startClosedAppNews');
    });

    test('the phone stops even when the server cannot be reached', () async {
      await news.update(plan());
      api.fail = Exception('offline');
      await news.update(null);
      expect(phone.last.method, 'stopClosedAppNews');
    });
  });

  group('the words', () {
    test('there is one for every kind that can be asked for', () {
      for (final language in ['uz', 'en']) {
        final json = closedNewsJson(
          plan(language: language),
          key: 'k',
          now: DateTime(2026, 12, 26),
        );
        final texts = json['texts']! as Map<String, Map<String, String>>;
        expect(texts.keys.toSet(), {
          for (final kind in AppNotificationKind.values)
            if (kind != AppNotificationKind.other) kind.name,
        });
        expect(texts['message']!['many'], contains('{n}'));
        for (final words in texts.values) {
          expect(words.values, everyElement(isNotEmpty));
        }
      }
    });
  });

  group('reminders', () {
    List<Map<String, Object?>> remindersAt(DateTime now, ImportantDate date) =>
        (closedNewsJson(plan(dates: [date]), key: null, now: now)['reminders']!
                as List)
            .cast();
    DateTime time(Object? value) =>
        DateTime.fromMillisecondsSinceEpoch(value! as int);
    ImportantDate day(DateTime date, {bool repeats = true}) => ImportantDate(
      id: 'd',
      title: 'Tug‘ilgan kun',
      kind: DateKind.birthday,
      date: date,
      repeats: repeats,
    );

    test('the day before and on the day, at nine in the morning', () {
      final list = remindersAt(
        DateTime(2026, 12, 26, 15),
        day(DateTime(1999, 3)),
      );
      expect(list.map((item) => (item['text'], time(item['at']))), [
        ('Ertaga', DateTime(2027, 2, 28, 9)),
        ('Bugun', DateTime(2027, 3, 1, 9)),
      ]);
      // "Tomorrow" is no longer true after midnight.
      expect(time(list.first['until']), DateTime(2027, 3));
    });

    test('nothing for a single day that is over', () {
      expect(
        remindersAt(
          DateTime(2026, 12, 26),
          day(DateTime(2026, 12, 25), repeats: false),
        ),
        isEmpty,
      );
    });

    test('only what is still ahead', () {
      final list = remindersAt(
        DateTime(2026, 12, 26, 8),
        day(DateTime(2000, 12, 26)),
      );
      expect(list.map((item) => item['text']), ['Bugun']);
    });
  });

  group('the question on the first tab', () {
    late FeaturesController features;

    setUp(() async {
      features = FeaturesController();
      await features.initialize();
      await features.refresh(() async => {'closed_notifications'});
    });

    void answerPermission(int answer) {
      messenger.setMockMethodCallHandler(_permission, (call) async {
        return call.method == 'checkNotificationPermission' ? 1 : answer;
      });
    }

    Widget screen() => testApp(
      ListenableBuilder(
        listenable: features,
        builder: (context, _) => Scaffold(
          body: ListView(
            children: [
              if (ClosedNewsCard.isNeeded(features))
                ClosedNewsCard(features: features),
            ],
          ),
        ),
      ),
    );

    testWidgets('yes asks Android, switches it on and is not asked again', (
      tester,
    ) async {
      answerPermission(0);
      await tester.pumpWidget(screen());
      expect(features.isActive(AppFeature.closedNotifications), isFalse);
      await tester.tap(find.text('Ha, yoqing'));
      await tester.pumpAndSettle();
      expect(features.isActive(AppFeature.closedNotifications), isTrue);
      expect(find.byType(ClosedNewsCard), findsNothing);
    });

    testWidgets('a no from Android leaves it off and says where to allow it', (
      tester,
    ) async {
      answerPermission(1);
      await tester.pumpWidget(screen());
      await tester.tap(find.text('Ha, yoqing'));
      await tester.pumpAndSettle();
      expect(features.isActive(AppFeature.closedNotifications), isFalse);
      expect(find.textContaining('ruxsat berilmagan'), findsOneWidget);
    });

    testWidgets('no is remembered', (tester) async {
      await tester.pumpWidget(screen());
      await tester.tap(find.text('Kerak emas'));
      await tester.pumpAndSettle();
      expect(find.byType(ClosedNewsCard), findsNothing);
      final next = FeaturesController();
      await next.initialize();
      expect(ClosedNewsCard.isNeeded(next), isFalse);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      useSmallPhone(tester, textScale: 2);
      await tester.pumpWidget(screen());
      expect(tester.takeException(), isNull);
    });

    test('is not there while the server cannot do it', () async {
      SharedPreferences.setMockInitialValues({});
      final older = FeaturesController();
      await older.initialize();
      expect(ClosedNewsCard.isNeeded(older), isFalse);
    });
  });
}
