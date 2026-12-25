import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:together/features/diary/private_notes.dart';

void main() {
  test('notes stay after the app is closed, newest first', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 25);
    final notes = PrivateNotesController('me', now: () => now);
    await notes.load();
    await notes.save('first');
    now = now.add(const Duration(minutes: 1));
    await notes.save('second');
    final second = notes.notes.first;
    await notes.save('second, changed', id: second.id);

    final again = PrivateNotesController('me');
    await again.load();
    expect(again.notes.map((n) => n.text), ['second, changed', 'first']);
    await again.delete(again.notes.first.id);
    expect(again.notes.single.text, 'first');
  });

  test('another account on the same phone does not see them', () async {
    SharedPreferences.setMockInitialValues({});
    final mine = PrivateNotesController('me');
    await mine.load();
    await mine.save('secret');
    final other = PrivateNotesController('other');
    await other.load();
    expect(other.notes, isEmpty);
  });

  test('notes from the first version are kept, once', () async {
    SharedPreferences.setMockInitialValues({
      'together_notes_v1': ['plain text', '{"id":"1","text":"json"}'],
    });
    final mine = PrivateNotesController('me');
    await mine.load();
    expect(mine.notes.map((n) => n.text), ['plain text', 'json']);
    expect({for (final note in mine.notes) note.id}, hasLength(2));

    final other = PrivateNotesController('other');
    await other.load();
    expect(other.notes, isEmpty);
  });
}
