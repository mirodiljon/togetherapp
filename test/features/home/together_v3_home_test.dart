import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/home/together_v3_home.dart';

void main() {
  testWidgets('renders paired state', (tester) async {
    await tester.pumpWidget(MaterialApp(home: TogetherV3Home(
      isDarkMode: false, onDarkModeChanged: (_) {}, onNotificationTap: () {},
      onPairingTap: () {}, onProfileTap: () {}, onChatTap: () {},
      onMemoriesTap: () {}, onDiaryTap: () {}, onNotesTap: () {},
      onLocationTap: () {}, onSettingsTap: () {},
      isLoading: false, error: null, onRetry: () {},
      userName: 'Alice', userEmoji: '😊', avatarUrl: null,
      partnerName: 'Bob', partnerAvatarUrl: null, isPaired: true,
      coupleId: 'abc', partnerOnline: true, unreadNotificationCount: 0,
      togetherDays: 42,
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('Alice'), findsOneWidget);
    expect(find.textContaining('Bob'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
  });
}
