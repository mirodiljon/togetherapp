import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/notifications/app_notifications_controller.dart';
import 'package:together/features/notifications/notifications_screen.dart';

import '../../support/app.dart';

const message = AppNotificationKind.message;
const diary = AppNotificationKind.diary;

class FakeNotificationsApi implements AppNotificationsApi {
  List<AppNotification> rows = [];
  final List<AppNotificationKind?> marked = [];
  bool failFetch = false;
  bool failMark = false;
  int unwatches = 0;
  late VoidCallback onNew;

  void add(AppNotificationKind kind, {DateTime? at, bool read = false}) {
    rows.insert(
      0,
      AppNotification(
        id: '${rows.length}',
        kind: kind,
        createdAt: at ?? DateTime.now(),
        isRead: read,
      ),
    );
  }

  @override
  Future<List<AppNotification>> fetch(String userId) async {
    if (failFetch) throw StateError('no network');
    return List.of(rows);
  }

  @override
  Future<void> markRead(String userId, AppNotificationKind? kind) async {
    if (failMark) throw StateError('no network');
    marked.add(kind);
  }

  @override
  Future<void> Function() watch(String userId, VoidCallback onNew) {
    this.onNew = onNew;
    return () async => unwatches++;
  }
}

void main() {
  late FakeNotificationsApi api;
  late AppNotificationsController controller;

  setUp(() {
    api = FakeNotificationsApi();
    controller = AppNotificationsController(api);
  });

  group('grouping', () {
    test('one line for a day of messages, days kept apart', () {
      final today = DateTime(2026, 12, 25, 10);
      final yesterday = DateTime(2026, 12, 24, 23);
      api
        ..add(message, at: yesterday, read: true)
        ..add(message, at: today)
        ..add(diary, at: today)
        ..add(message, at: today.add(const Duration(hours: 1)));
      final groups = groupNotifications(api.rows);
      expect(groups.map((g) => (g.kind, g.count, g.unread)), [
        (message, 2, 2),
        (diary, 1, 1),
        (message, 1, 0),
      ]);
      expect(groups.first.latest, today.add(const Duration(hours: 1)));
    });

    test('an unknown kind from a newer server does not break the list', () {
      final item = AppNotification.fromRow({
        'id': 1,
        'kind': 'something_new',
        'created_at': '2026-12-25T10:00:00Z',
        'read_at': null,
      });
      expect(item.kind, AppNotificationKind.other);
      expect(item.isRead, isFalse);
    });
  });

  group('counting', () {
    tearDown(() => controller.dispose());

    test('counts what is unread, for each tab too', () async {
      api
        ..add(message)
        ..add(message)
        ..add(diary)
        ..add(diary, read: true);
      controller.start('me');
      await pumpEventQueue();
      expect(controller.unreadCount, 3);
      expect(controller.unreadOf(message), 2);
      expect(controller.unreadOf(diary), 1);
    });

    test('what arrives on the open tab counts as seen', () async {
      controller
        ..start('me')
        ..setVisibleKind(message);
      await pumpEventQueue();
      api
        ..add(message)
        ..add(diary);
      await controller.reload();
      await pumpEventQueue();
      expect(controller.unreadOf(message), 0);
      expect(controller.unreadOf(diary), 1);
      expect(api.marked, [message]);
    });

    test('a mark that was not saved is taken back', () async {
      api
        ..add(message)
        ..failMark = true;
      controller.start('me');
      await pumpEventQueue();
      await controller.markRead();
      expect(controller.unreadCount, 1);
    });

    test('a failed refresh keeps the list', () async {
      api.add(message);
      controller.start('me');
      await pumpEventQueue();
      api.failFetch = true;
      await controller.reload();
      expect(controller.items, hasLength(1));
      expect(controller.error, isNotNull);
    });

    test('another account starts empty', () async {
      api.add(message);
      controller.start('me');
      await pumpEventQueue();
      controller.start('somebody else');
      expect(controller.items, isEmpty);
      await pumpEventQueue();
      expect(api.unwatches, 1);
    });
  });

  testWidgets('many events at once cause one reload', (tester) async {
    controller.start('me');
    await tester.pump();
    api
      ..add(message)
      ..onNew()
      ..add(message)
      ..onNew();
    expect(controller.unreadCount, 0);
    await tester.pump(const Duration(milliseconds: 400));
    expect(controller.unreadCount, 2);
    controller.dispose();
  });

  testWidgets('the page says when there is nothing, in both languages', (
    tester,
  ) async {
    controller.start('me');
    for (final language in ['uz', 'en']) {
      await tester.pumpWidget(
        testApp(
          NotificationsScreen(
            controller: controller,
            partnerName: 'Laylo',
            onOpen: (_) {},
          ),
          language: language,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ListTile), findsNothing);
    }
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('a line opens its tab', (tester) async {
    useSmallPhone(tester, textScale: 1.6);
    api
      ..add(message)
      ..add(message);
    controller.start('me');
    AppNotificationKind? opened;
    await tester.pumpWidget(
      testApp(
        NotificationsScreen(
          controller: controller,
          partnerName: 'Laylo',
          onOpen: (kind) => opened = kind,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('2 ta yangi xabar'));
    await tester.pumpAndSettle();
    expect(opened, message);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  group('parts of the app that are switched off', () {
    test('are not counted, and come back when switched on', () async {
      api
        ..add(message)
        ..add(AppNotificationKind.question);
      controller
        ..setHiddenKinds({AppNotificationKind.question})
        ..start('me');
      await pumpEventQueue();
      expect(controller.unreadCount, 1);
      controller.setHiddenKinds({});
      expect(controller.unreadCount, 2);
    });

    test('news is told once, and never for a hidden part', () async {
      final news = <AppNotificationKind>[];
      api.add(message);
      controller
        ..onNews = news.add
        ..start('me');
      await pumpEventQueue();
      expect(news, isEmpty, reason: 'what was there before is not news');

      api.add(AppNotificationKind.question);
      await controller.reload();
      await controller.reload();
      expect(news, [AppNotificationKind.question]);

      controller.setHiddenKinds({AppNotificationKind.wish});
      api.add(AppNotificationKind.wish);
      await controller.reload();
      expect(news, [AppNotificationKind.question]);
    });
  });
}
