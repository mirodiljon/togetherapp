import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:together/core/photo_picker.dart';
import 'package:together/features/chat/supabase_chat_api.dart';
import 'package:together/features/memories/memories_api.dart';

import '../../support/fake_server.dart';

void main() {
  late FakeServer server;
  late SupabaseMemoriesApi api;
  late SupabaseClient client;

  const me = FakeServer.me;
  const couple = FakeServer.couple;

  setUp(() async {
    server = await FakeServer.start();
    client = await server.signedIn();
    api = SupabaseMemoriesApi(client, coupleId: couple, userId: me);
  });

  NewMemory photo(String name) => NewMemory(
    photo: NewPhoto(Uint8List.fromList([1, 2, 3]), name),
    caption: '  Tog‘da ',
    date: DateTime.utc(2026, 12, 20),
  );

  List<Map<String, dynamic>> stored() => server.rows['memories'] ?? [];

  test('stores the file where the rules allow it, then the memory', () async {
    await api.add(photo('IMG 0001.HEIC'));

    // The same pattern the storage and the table rules check.
    final path = stored().single['image_url'] as String;
    expect(path, matches('^$couple/${me}_[0-9]+\\.heic\$'));
    expect(server.files, {'memories/$path': 'image/heic'});
    expect(stored().single, containsPair('caption', 'Tog‘da'));
    expect(stored().single, containsPair('user_id', me));
    expect(
      stored().single,
      containsPair('memory_date', '2026-12-20T00:00:00.000Z'),
    );
  });

  test('a lost answer does not end in the same memory twice', () async {
    final memory = photo('a.jpg');
    server.loseAnswer = (call) => call.path.contains('/storage/');
    await expectLater(api.add(memory), throwsA(anything));
    expect(stored(), isEmpty);

    // The file did arrive, and now the answer about the row gets lost.
    server.loseAnswer = (call) =>
        call.method == 'POST' && call.path.contains('/rest/');
    await expectLater(api.add(memory), throwsA(anything));
    expect(stored(), hasLength(1));

    server.loseAnswer = null;
    await api.add(memory);
    expect(stored(), hasLength(1));
    expect(server.files, hasLength(1));
  });

  test('giving up removes the file, but not of a memory that exists', () async {
    final refused = photo('a.jpg');
    server.refuse = (call) =>
        call.path.contains('/rest/') && call.method == 'POST'
        ? (status: 403, body: {'code': '42501', 'message': 'refused'})
        : null;
    await expectLater(api.add(refused), throwsA(isA<PostgrestException>()));
    expect(server.files, hasLength(1));
    await api.giveUp(refused);
    expect(server.files, isEmpty);

    final arrived = photo('b.jpg');
    server
      ..refuse = null
      ..loseAnswer = (call) =>
          call.method == 'POST' && call.path.contains('/rest/');
    await expectLater(api.add(arrived), throwsA(anything));
    server.loseAnswer = null;
    await api.giveUp(arrived);
    expect(stored(), hasLength(1));
    expect(server.files, hasLength(1));
  });

  test('deleting a memory takes its file along', () async {
    await api.add(photo('a.jpg'));
    final row = stored().single;
    await api.delete('${row['id']}', '${row['image_url']}');
    expect(stored(), isEmpty);
    expect(server.files, isEmpty);
    await expectLater(api.delete('404', 'x'), throwsStateError);
  });

  test('a chat photo keeps its file when only the answer is lost', () async {
    final chat = SupabaseChatApi(client, coupleId: couple, userId: me);
    final bytes = Uint8List.fromList([1, 2, 3]);
    final sent = await chat.sendImage(bytes, 'a.png');
    expect(sent.mediaPath, matches('^$couple/${me}_[0-9]+\\.png\$'));
    expect(server.files['chat-attachments/${sent.mediaPath}'], 'image/png');

    server.loseAnswer = (call) => call.path.endsWith('/messages');
    await expectLater(chat.sendImage(bytes, 'b.png'), throwsA(anything));
    expect(server.rows['messages'], hasLength(2));
    expect(server.files, hasLength(2));

    server
      ..loseAnswer = null
      ..refuse = (call) => call.path.endsWith('/messages')
          ? (status: 403, body: {'code': '42501', 'message': 'refused'})
          : null;
    await expectLater(chat.sendImage(bytes, 'c.png'), throwsA(anything));
    expect(server.files, hasLength(2));
  });
}
