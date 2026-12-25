import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/home/together_v3_home.dart';

import '../../support/app.dart';

void main() {
  late List<String> taps;

  Widget home({
    bool isPaired = true,
    int unreadMessages = 0,
    String userName = 'Alice',
    String partnerName = 'Bob',
  }) {
    VoidCallback tap(String name) =>
        () => taps.add(name);
    return Scaffold(
      body: TogetherV3Home(
        userName: userName,
        userEmoji: '😊',
        avatarUrl: null,
        partnerName: partnerName,
        partnerEmoji: '',
        partnerAvatarUrl: null,
        isPaired: isPaired,
        partnerOnline: true,
        togetherDays: 42,
        pairedSince: DateTime(2026, 11, 13),
        unreadNotifications: unreadMessages,
        unreadMessages: unreadMessages,
        unreadDiary: 0,
        onRefresh: () async => taps.add('refresh'),
        onNotifications: tap('notifications'),
        onPairing: tap('pairing'),
        onProfile: tap('profile'),
        onSettings: tap('settings'),
        onChat: tap('chat'),
        onMemories: tap('memories'),
        onDiary: tap('diary'),
        onNotes: tap('notes'),
        onLocation: tap('location'),
      ),
    );
  }

  setUp(() => taps = []);

  testWidgets('shows both people and the days together', (tester) async {
    await tester.pumpWidget(testApp(home()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Alice'), findsWidgets);
    expect(find.textContaining('Bob'), findsWidgets);
    expect(find.text('42'), findsOneWidget);
  });

  for (final language in ['uz', 'en']) {
    for (final dark in [false, true]) {
      for (final paired in [false, true]) {
        testWidgets(
          'fits a small phone with large text '
          '($language, dark: $dark, paired: $paired)',
          (tester) async {
            useSmallPhone(tester, textScale: 1.5);
            await tester.pumpWidget(
              testApp(
                home(
                  isPaired: paired,
                  unreadMessages: 120,
                  userName: 'Muhammadyusufxon Abdurahmonov',
                  partnerName: 'Robiyaxon Abdurahmonova-Karimova',
                ),
                language: language,
                dark: dark,
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }
}
