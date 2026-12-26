import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/glass/glass_tab_bar.dart';
import 'package:together/core/photo_picker.dart';
import 'package:together/features/memories/memories_api.dart';
import 'package:together/features/memories/together_v3_memories.dart';

import '../../support/app.dart';

class FakeMemoriesApi implements MemoriesApi {
  final List<Map<String, dynamic>> rows = [];
  final List<NewMemory> tries = [];
  final List<NewMemory> givenUp = [];
  Object? failure;

  @override
  Future<void> add(NewMemory memory) async {
    tries.add(memory);
    if (failure case final failure?) throw failure;
    rows.insert(0, {
      'id': '${rows.length}',
      'user_id': 'me',
      'image_url': 'couple/me_1.jpg',
      'caption': memory.caption,
      'memory_date': memory.date.toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> giveUp(NewMemory memory) async => givenUp.add(memory);
  @override
  Future<List<Map<String, dynamic>>> newest(int limit) async => List.of(rows);
  @override
  Future<String> photoLink(String path) async => throw StateError('no link');
  @override
  Future<void> setFavorite(String id, bool favorite) async {}
  @override
  Future<void> delete(String id, String path) async =>
      rows.removeWhere((row) => row['id'] == id);
  @override
  void Function() listen({
    required VoidCallback onStored,
    required void Function(Object? id) onDeleted,
  }) => () {};
}

void main() {
  late FakeMemoriesApi api;
  setUp(() => api = FakeMemoriesApi());

  Future<void> open(WidgetTester tester, {double textScale = 1}) async {
    useSmallPhone(tester, textScale: textScale);
    await tester.pumpWidget(
      testApp(
        underTabBar(
          TogetherV3Memories(
            onBack: () {},
            api: api,
            currentUserId: 'me',
            partnerName: 'Laylo',
            pickPhoto: (_, {required maxSize, required quality}) async =>
                NewPhoto(tinyPhoto, 'a.png'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> addPhoto(WidgetTester tester, String caption) async {
    await tester.tap(find.byTooltip('Rasm qo‘shish'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, caption);
    await tester.tap(find.text('Yuklash'));
    await tester.pumpAndSettle();
  }

  testWidgets('adds a photo with its caption', (tester) async {
    await open(tester);
    expect(find.text('Hali xotira yo‘q'), findsOneWidget);
    await addPhoto(tester, 'Dengizda');
    expect(find.text('Dengizda'), findsOneWidget);
    expect(find.text('Hali xotira yo‘q'), findsNothing);
  });

  testWidgets('the last photos can be scrolled clear of the bar', (
    tester,
  ) async {
    api.rows.addAll([
      for (var i = 0; i < 11; i++)
        {
          'id': '$i',
          'user_id': 'me',
          'image_url': 'couple/me_$i.jpg',
          'caption': 'Rasm $i',
          'memory_date': '2026-12-01T00:00:00Z',
        },
    ]);
    await open(tester);
    expect(tester.getRect(find.byType(CustomScrollView)).bottom, 640);
    final scroll = Scrollable.of(tester.element(find.byType(ChoiceChip).first))
        .position;
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byKey(const ValueKey<dynamic>('10'))).bottom,
      lessThan(tester.getRect(find.byType(GlassTabBar)).top),
    );
  });

  testWidgets('a photo that did not get through waits for another try', (
    tester,
  ) async {
    await open(tester, textScale: 1.5);
    api.failure = Exception('SocketException');
    await addPhoto(tester, 'Dengizda');
    expect(find.text('Rasm hali yuklanmadi'), findsOneWidget);
    expect(find.textContaining('Internet bilan aloqa yo‘q'), findsOneWidget);

    api.failure = null;
    await tester.tap(find.text('Qayta yuklash'));
    await tester.pumpAndSettle();
    expect(find.text('Rasm hali yuklanmadi'), findsNothing);
    expect(find.text('Dengizda'), findsOneWidget);
    // The very same memory, so the server can tell it from a new one.
    expect(api.tries, hasLength(2));
    expect(identical(api.tries.first, api.tries.last), isTrue);
  });

  testWidgets('an unsent photo can be dropped', (tester) async {
    await open(tester);
    api.failure = Exception('refused');
    await addPhoto(tester, '');
    await tester.tap(find.text('Bekor qilish'));
    await tester.pumpAndSettle();
    expect(find.text('Rasm hali yuklanmadi'), findsNothing);
    expect(api.givenUp, api.tries);
  });

  testWidgets('the form fits above the keyboard on a small phone', (
    tester,
  ) async {
    await open(tester, textScale: 1.5);
    await tester.tap(find.byTooltip('Rasm qo‘shish'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 560);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Yuklash').hitTestable(), findsOneWidget);
  });
}
