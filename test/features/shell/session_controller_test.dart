import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/photo_picker.dart';
import 'package:together/features/pairing/ended_pair.dart';
import 'package:together/features/shell/session_controller.dart';

class FakeSessionApi implements SessionApi {
  Map<String, dynamic> profile = {
    'display_name': ' Mirodil ',
    'avatar_path': 'me/a.png',
  };
  PairInfo? pair;
  bool failProfile = false;
  bool failPhotos = false;
  int signed = 0;
  Completer<void>? gate;

  @override
  String? get userId => 'me';
  @override
  String? get email => 'me@example.com';

  @override
  Future<Map<String, dynamic>> loadMyProfile() async {
    final result = Map.of(profile);
    await gate?.future;
    if (failProfile) throw const FormatException('profile');
    return result;
  }

  @override
  Future<PairInfo?> loadPair() async => pair;

  @override
  Future<EndedPair?> loadEndedPair() async => null;
  @override
  Future<void> leaveEndedPair() async {}

  @override
  Future<String> signAvatar(String path) async {
    if (failPhotos) throw StateError('no photo');
    return 'https://photos.example/$path?n=${signed++}';
  }

  @override
  Future<void> saveProfile(Map<String, dynamic> changes) async =>
      profile = {...profile, ...changes};

  @override
  Future<String> uploadAvatar(NewPhoto photo) async => 'me/${photo.name}';
  @override
  Future<void> removeOldAvatars(Set<String> keep) async {}
}

void main() {
  late FakeSessionApi api;
  late DateTime now;
  late SessionController session;

  setUp(() {
    api = FakeSessionApi();
    now = DateTime(2026, 12, 25, 9);
    session = SessionController(api, now: () => now);
  });
  tearDown(() => session.dispose());

  test('loads the person and the pair', () async {
    api.pair = PairInfo(
      coupleId: 'c',
      partnerProfile: const {'id': 'partner', 'display_name': 'Laylo'},
      pairedSince: DateTime(2026, 12, 24, 23, 50),
    );
    expect(session.isLoading, isTrue);
    expect(await session.refresh(), isTrue);
    expect(session.isLoading, isFalse);
    expect(session.userName, 'Mirodil');
    expect(session.partnerName, 'Laylo');
    expect(session.partnerId, 'partner');
    expect(session.togetherDays, 2);
  });

  test('without a pair there are no days to count', () async {
    await session.refresh();
    expect(session.isPaired, isFalse);
    expect(session.togetherDays, 0);
  });

  test('a photo that cannot be loaded does not stop the app', () async {
    api.failPhotos = true;
    expect(await session.refresh(), isTrue);
    expect(session.userName, 'Mirodil');
    expect(session.avatarUrl, isNull);
  });

  test('the photo link is reused until it is about to run out', () async {
    await session.refresh();
    final first = session.avatarUrl;
    await session.refresh();
    expect(session.avatarUrl, first);
    now = now.add(const Duration(minutes: 51));
    await session.refresh();
    expect(session.avatarUrl, isNot(first));
  });

  test('shows the real reason when the first load fails', () async {
    api.failProfile = true;
    expect(await session.refresh(), isFalse);
    expect(session.error, isA<FormatException>());
  });

  test('a failed refresh keeps what is on screen', () async {
    await session.refresh();
    api.failProfile = true;
    expect(await session.refresh(), isFalse);
    expect(session.error, isNull);
    expect(session.userName, 'Mirodil');
  });

  test('a slow old answer does not replace a newer one', () async {
    final slow = api.gate = Completer<void>();
    final first = session.refresh();
    api
      ..gate = null
      ..profile = {'display_name': 'New name'};
    await session.refresh();
    slow.complete();
    await first;
    expect(session.userName, 'New name');
  });

  test('a saved name shows at once', () async {
    await session.refresh();
    await session.saveProfile({'display_name': 'Kosim'});
    expect(session.userName, 'Kosim');
  });
}
