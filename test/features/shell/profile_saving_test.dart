import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/photo_picker.dart';
import 'package:together/features/shell/session_controller.dart';

import '../../support/fake_server.dart';

void main() {
  late FakeServer server;
  late SessionController session;
  const me = FakeServer.me;

  setUp(() async {
    server = await FakeServer.start();
    server.rows['profiles'] = [
      {'id': me, 'display_name': 'Aziz', 'avatar_path': '$me/avatar_1.jpg'},
    ];
    server.files.addAll({
      'avatars/$me/avatar_0.jpg': 'image/jpeg',
      'avatars/$me/avatar_1.jpg': 'image/jpeg',
    });
    session = SessionController(SupabaseSessionApi(await server.signedIn()));
    addTearDown(session.dispose);
    await session.refresh();
    server.calls.clear();
  });

  NewPhoto photo(String name) => NewPhoto(Uint8List.fromList([1, 2, 3]), name);
  Map<String, dynamic> profile() => server.rows['profiles']!.single;

  test('stores the name and a new photo, and drops the oldest photo', () async {
    await session.saveProfile({
      'display_name': 'Azizbek',
    }, photo: photo('a.webp'));

    expect(profile()['display_name'], 'Azizbek');
    final path = profile()['avatar_path'] as String;
    // The same pattern the storage rule checks.
    expect(path, matches('^$me/avatar_[0-9]+\\.webp\$'));
    expect(server.files.keys, {'avatars/$me/avatar_1.jpg', 'avatars/$path'});
    expect(server.files['avatars/$path'], 'image/webp');
    expect(session.userName, 'Azizbek');
  });

  test('trying again does not send the photo a second time', () async {
    final chosen = photo('a.png');
    server.refuse = (call) => call.method == 'PATCH'
        ? (status: 500, body: {'message': 'try later'})
        : null;
    await expectLater(
      session.saveProfile({'display_name': 'Azizbek'}, photo: chosen),
      throwsA(anything),
    );
    expect(session.userName, 'Aziz');

    server.refuse = null;
    await session.saveProfile({'display_name': 'Azizbek'}, photo: chosen);
    final uploads = server.calls.where(
      (call) =>
          call.method == 'POST' &&
          call.path.startsWith('/storage/v1/object/avatars/'),
    );
    expect(uploads, hasLength(1));
    expect(session.userName, 'Azizbek');
  });

  test('what was stored shows even when loading it again fails', () async {
    server.refuse = (call) => call.method == 'GET'
        ? (status: 500, body: {'message': 'try later'})
        : null;
    await session.saveProfile({'display_name': 'Azizbek'});
    expect(session.userName, 'Azizbek');
  });

  test('says so when the server skipped the change', () async {
    server.rows['profiles'] = [];
    await expectLater(
      session.saveProfile({'display_name': 'Azizbek'}),
      throwsStateError,
    );
  });
}
