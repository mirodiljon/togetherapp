import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:together/features/notifications/app_notifications_controller.dart';
import 'package:together/features/thinking/heart_moment.dart';
import 'package:together/features/thinking/heart_watcher.dart';
import 'package:together/features/thinking/thinking_button.dart';

import '../../support/app.dart';
import '../../support/fake_notifications.dart';

const thinking = AppNotificationKind.thinking;

void main() {
  group('the button', () {
    testWidgets('sends once, then rests for half a minute', (tester) async {
      var sent = 0;
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: ThinkingButton(
              partnerName: 'Laylo',
              onSend: () async => sent++,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Seni o‘yladim'));
      await tester.pumpAndSettle();
      expect(sent, 1);
      expect(find.text('Laylo biladi'), findsOneWidget);
      await tester.tap(find.text('Laylo biladi'));
      await tester.pump();
      expect(sent, 1);

      await tester.pump(ThinkingButton.pause);
      await tester.tap(find.text('Seni o‘yladim'));
      await tester.pumpAndSettle();
      expect(sent, 2);
      await tester.pump(ThinkingButton.pause);
    });

    testWidgets('says why it was not sent and can be tried again', (
      tester,
    ) async {
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: ThinkingButton(
              partnerName: 'Laylo',
              onSend: () async => throw const PostgrestException(
                message: 'It was sent just now, wait half a minute.',
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Seni o‘yladim'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hozirgina yubordingiz'), findsOneWidget);
      expect(find.text('Seni o‘yladim'), findsOneWidget);
    });

    testWidgets('fits a small phone with large text and a long name', (
      tester,
    ) async {
      useSmallPhone(tester, textScale: 2);
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: ListView(
              children: [
                ThinkingButton(
                  partnerName: 'Robiyaxon Abdurahmonova-Karimova',
                  onSend: () async {},
                ),
              ],
            ),
          ),
          language: 'en',
        ),
      );
      await tester.tap(find.byType(ThinkingButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pump(ThinkingButton.pause);
    });
  });

  testWidgets('the phone beats, the heart shows and goes by itself', (
    tester,
  ) async {
    final calls = <String>[];
    const channel = MethodChannel('together/phone');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      testApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showHeartMoment(context, partnerName: 'Laylo'),
            child: const Text('tap'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('tap'));
    await tester.pump(const Duration(milliseconds: 800));
    expect(calls, ['heartbeat']);
    expect(find.text('Laylo sizni o‘yladi'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Laylo sizni o‘yladi'), findsNothing);
  });

  group('when a heart is shown', () {
    late FakeNotificationsApi api;
    late AppNotificationsController notifications;
    late HeartWatcher watcher;
    var looking = true;
    var shown = 0;

    setUp(() {
      looking = true;
      shown = 0;
      api = FakeNotificationsApi();
      notifications = AppNotificationsController(api);
      watcher = HeartWatcher(
        notifications,
        canShow: () => looking,
        show: () => shown++,
      );
      notifications.addListener(watcher.check);
    });

    test('one that waited is shown when the app opens', () async {
      api
        ..add(thinking)
        ..add(thinking);
      notifications.start('me');
      await pumpEventQueue();
      expect(shown, 1);
      expect(notifications.unreadOf(thinking), 0);
      expect(api.marked, [thinking]);
    });

    test('nothing beats while the app is in the background', () async {
      looking = false;
      api.add(thinking);
      notifications.start('me');
      await pumpEventQueue();
      expect(shown, 0);
      looking = true;
      watcher.check();
      expect(shown, 1);
    });

    test('it does not repeat when marking it read fails', () async {
      api
        ..add(thinking)
        ..failMark = true;
      notifications.start('me');
      await pumpEventQueue();
      await notifications.reload();
      expect(shown, 1);
      api.add(thinking);
      await notifications.reload();
      expect(shown, 2);
    });

    test('switched off, it stays quiet', () async {
      notifications.setHiddenKinds({thinking});
      api.add(thinking);
      notifications.start('me');
      await pumpEventQueue();
      expect(shown, 0);
    });

    test('a message is not a heart', () async {
      api.add(AppNotificationKind.message);
      notifications.start('me');
      await pumpEventQueue();
      expect(shown, 0);
    });
  });
}
