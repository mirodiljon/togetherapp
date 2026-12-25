import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/diary/diary_controller.dart';

DiaryEntry entry(String id, int day, {String author = 'me', String? title}) =>
    DiaryEntry(
      id: id,
      authorId: author,
      title: title ?? 'Entry $id',
      body: '',
      date: DateTime(2026, 12, day),
      createdAt: DateTime(2026, 12, day, 12),
    );

class FakeDiaryApi implements DiaryApi {
  List<DiaryEntry> rows = [];
  bool fail = false;
  int loads = 0;
  bool listening = false;
  late ValueChanged<DiaryChange> onChange;

  @override
  Future<List<DiaryEntry>> load({
    required int offset,
    required int limit,
  }) async {
    loads++;
    if (fail) throw StateError('no network');
    final sorted = [...rows]..sort(DiaryEntry.newestFirst);
    return sorted.skip(offset).take(limit).toList();
  }

  @override
  Future<DiaryEntry> add(DiaryDraft draft) async {
    if (fail) throw StateError('no network');
    final row = DiaryEntry(
      id: 'new',
      authorId: 'me',
      title: draft.title,
      body: draft.body,
      date: draft.date,
      createdAt: draft.date,
    );
    rows.add(row);
    return row;
  }

  @override
  Future<DiaryEntry> update(String id, DiaryDraft draft) async {
    if (fail) throw StateError('no network');
    return entry(id, draft.date.day, title: draft.title);
  }

  @override
  Future<void> delete(String id) async {
    if (fail) throw StateError('not yours');
    rows.removeWhere((row) => row.id == id);
  }

  @override
  VoidCallback listen(ValueChanged<DiaryChange> onChange) {
    listening = true;
    this.onChange = onChange;
    return () => listening = false;
  }
}

void main() {
  late FakeDiaryApi api;
  late DiaryController diary;
  final draft = DiaryDraft(
    title: 'Qor',
    body: 'Birinchi qor',
    date: DateTime(2026, 12, 25),
  );

  setUp(() {
    api = FakeDiaryApi();
    diary = DiaryController(api, pageSize: 3);
  });

  Iterable<String> ids() => diary.entries.map((e) => e.id);

  test('shows the newest day first and loads the rest on demand', () async {
    api.rows = [for (var i = 1; i <= 5; i++) entry('$i', i)];
    diary.start();
    expect(diary.isFirstLoad, isTrue);
    await pumpEventQueue();
    expect(ids(), ['5', '4', '3']);
    expect(diary.hasMore, isTrue);
    await diary.loadMore();
    expect(ids(), ['5', '4', '3', '2', '1']);
    expect(diary.hasMore, isFalse);
    diary.dispose();
  });

  test('what the partner writes appears by itself, without doubles', () async {
    diary.start();
    await pumpEventQueue();
    api.onChange(DiaryEntryStored(entry('a', 20, author: 'partner')));
    api.onChange(DiaryEntryStored(entry('a', 20, title: 'Changed')));
    expect(diary.entries.single.title, 'Changed');
    api.onChange(const DiaryEntryRemoved('a'));
    api.onChange(const DiaryEntryRemoved('unknown'));
    expect(diary.entries, isEmpty);
    diary.dispose();
  });

  test('a saved entry shows once even when realtime repeats it', () async {
    diary.start();
    await pumpEventQueue();
    await diary.save(draft);
    api.onChange(DiaryEntryStored(diary.entries.single));
    expect(diary.entries, hasLength(1));
    diary.dispose();
  });

  test('what was not stored or removed does not change the list', () async {
    api.rows = [entry('1', 1)];
    diary.start();
    await pumpEventQueue();
    api.fail = true;
    await expectLater(diary.save(draft), throwsStateError);
    await expectLater(diary.save(draft, id: '1'), throwsStateError);
    await expectLater(diary.delete('1'), throwsStateError);
    expect(diary.entries.single.title, 'Entry 1');
    diary.dispose();
  });

  test('a failed refresh keeps the list and says so', () async {
    api.rows = [entry('1', 1)];
    diary.start();
    await pumpEventQueue();
    api.fail = true;
    await diary.reload();
    expect(ids(), ['1']);
    expect(diary.error, isNotNull);
    api.fail = false;
    await diary.reload();
    expect(diary.error, isNull);
    diary.dispose();
  });

  test('stops listening when it is closed', () async {
    diary.start();
    await pumpEventQueue();
    diary.dispose();
    expect(api.listening, isFalse);
  });
}
