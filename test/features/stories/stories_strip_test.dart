import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/stories/stories_api.dart';
import 'package:together/features/stories/together_v3_stories.dart';

import '../../support/app.dart';

class FakeStoriesApi implements StoriesApi {
  FakeStoriesApi(this.rows);

  final List<Map<String, dynamic>> rows;
  final List<String> seen = [];
  final List<NewStory> added = [];
  final List<String> deleted = [];
  int purges = 0;

  @override
  Future<List<Map<String, dynamic>>> active() async => rows;

  @override
  Future<String> photoLink(String path) async => 'https://example.test/$path';

  @override
  Future<void> add(NewStory story) async => added.add(story);

  @override
  Future<void> markSeen(String id) async => seen.add(id);

  @override
  Future<void> delete(String id, String? path) async => deleted.add(id);

  @override
  Future<void> purgeExpired() async => purges++;

  @override
  void Function() listen({required VoidCallback onChanged}) => () {};
}

Map<String, dynamic> _story({
  required String id,
  required String userId,
  String? caption,
  String? seenAt,
}) => {
  'id': id,
  'user_id': userId,
  'image_url': null,
  'caption': caption,
  'seen_at': seenAt,
  'created_at': DateTime.now().toIso8601String(),
  'expires_at': DateTime.now().add(const Duration(hours: 20)).toIso8601String(),
};

void main() {
  testWidgets('shows a bubble for each person who has a story', (tester) async {
    useSmallPhone(tester);
    final api = FakeStoriesApi([
      _story(id: 'm1', userId: 'me', caption: 'mening gapim', seenAt: 'x'),
      _story(id: 't1', userId: 'them', caption: 'sevgilim'),
    ]);

    await tester.pumpWidget(testApp(Scaffold(body: StoriesStrip(
      api: api,
      currentUserId: 'me',
      userName: 'Men',
      partnerName: 'Dilnoza',
      onReply: () {},
    ))));
    await tester.pumpAndSettle();

    expect(find.text('Dilnoza'), findsOneWidget);
    expect(find.text('Siz'), findsOneWidget);
    expect(api.purges, 1);
  });

  testWidgets('with no stories only the add bubble shows', (tester) async {
    useSmallPhone(tester);
    final api = FakeStoriesApi([]);

    await tester.pumpWidget(testApp(Scaffold(body: StoriesStrip(
      api: api,
      currentUserId: 'me',
      userName: 'Men',
      partnerName: 'Dilnoza',
      onReply: () {},
    ))));
    await tester.pumpAndSettle();

    expect(find.text('Dilnoza'), findsNothing);
    expect(find.text('Siz'), findsNothing);
    expect(find.text('Qo\u2018shish'), findsOneWidget);
  });

  testWidgets('opening my partner\u2019s story shows it and marks it seen',
      (tester) async {
    useSmallPhone(tester);
    final api = FakeStoriesApi([
      _story(id: 't1', userId: 'them', caption: 'seni sog\u2018indim'),
    ]);

    await tester.pumpWidget(testApp(Scaffold(body: StoriesStrip(
      api: api,
      currentUserId: 'me',
      userName: 'Men',
      partnerName: 'Dilnoza',
      onReply: () {},
    ))));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dilnoza'));
    await tester.pumpAndSettle();

    expect(find.text('seni sog\u2018indim'), findsOneWidget);
    expect(api.seen, contains('t1'));
    // A partner's story offers a reply, not a delete.
    expect(find.text('Javob yozish'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
  });

  testWidgets('my own story offers delete, not reply', (tester) async {
    useSmallPhone(tester);
    final api = FakeStoriesApi([
      _story(id: 'm1', userId: 'me', caption: 'bugungi kun', seenAt: 'x'),
    ]);

    await tester.pumpWidget(testApp(Scaffold(body: StoriesStrip(
      api: api,
      currentUserId: 'me',
      userName: 'Men',
      partnerName: 'Dilnoza',
      onReply: () {},
    ))));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Siz'));
    await tester.pumpAndSettle();

    expect(find.text('bugungi kun'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    expect(find.text('Javob yozish'), findsNothing);
    expect(api.seen, isEmpty);
  });
}
