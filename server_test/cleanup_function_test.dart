import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/photo_picker.dart';
import 'package:together/features/chat/supabase_chat_api.dart';
import 'package:together/features/memories/memories_api.dart';

import 'support.dart';

const _secret = String.fromEnvironment('WEBHOOK_SECRET');

/// The clean-up function `couple-storage-cleanup` against a real server.
///
/// The app doesn't need it, so this runs only when its secret is passed on:
/// see supabase/README.md.
void main() {
  Future<(int, String)> call(Object body, {String secret = _secret}) async {
    final http = HttpClient();
    try {
      final request = await http.postUrl(
        Uri.parse('$serverUrl/functions/v1/couple-storage-cleanup'),
      );
      request.headers
        ..set('Authorization', 'Bearer $secret')
        ..contentType = ContentType.json;
      request.write(jsonEncode(body));
      final response = await request.close();
      return (
        response.statusCode,
        await response.transform(utf8.decoder).join(),
      );
    } finally {
      http.close(force: true);
    }
  }

  Map<String, Object> ended(String couple) => {
    'type': 'UPDATE',
    'schema': 'public',
    'table': 'couples',
    'record': {'id': couple, 'status': 'disconnecting'},
    'old_record': {'id': couple, 'status': 'active'},
  };

  test('the clean-up function removes only an ended pair', () async {
    refuseRealServers();
    final aziz = Person('Aziz');
    final laylo = Person('Laylo');
    addTearDown(aziz.leave);
    addTearDown(laylo.leave);
    await (aziz.join(), laylo.join()).wait;
    final couple = await pair(aziz, laylo);

    final chat = SupabaseChatApi(
      aziz.client,
      coupleId: couple,
      userId: aziz.id,
    );
    final memories = SupabaseMemoriesApi(
      laylo.client,
      coupleId: couple,
      userId: laylo.id,
    );
    await chat.sendImage(png, 'a.png');
    await memories.add(
      NewMemory(
        photo: NewPhoto(png, 'b.png'),
        caption: '',
        date: DateTime(2026, 12, 1),
      ),
    );
    final picture =
        (await aziz.client.storage.from('chat-attachments').list(path: couple))
            .single;
    final path = '$couple/${picture.name}';
    expect(await opens(laylo, 'chat-attachments', path), isTrue);

    expect((await call(ended(couple), secret: 'wrong')).$1, 401);
    expect((await call({'type': 'INSERT'})).$1, 400);
    expect((await call(ended(couple))).$1, 409, reason: 'still a pair');
    await aziz.client.rpc<dynamic>('request_pair_disconnect');
    expect((await call(ended(couple))).$1, 409, reason: 'one yes only');
    expect(await opens(laylo, 'chat-attachments', path), isTrue);

    expect(await laylo.client.rpc<dynamic>('request_pair_disconnect'), true);
    expect((await call(ended(couple))).$1, 200);
    expect(await opens(aziz, 'chat-attachments', path), isFalse);
    expect(await aziz.session.loadEndedPair(), isNull);
    expect(await laylo.session.loadEndedPair(), isNull);
    expect((await call(ended(couple))).$1, 200, reason: 'twice is no harm');

    expect(await pair(laylo, aziz), isNot(couple));
  }, skip: _secret.isEmpty ? 'needs the secret of the function' : false);
}
