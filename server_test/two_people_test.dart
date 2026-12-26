import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:together/core/features.dart';
import 'package:together/core/photo_picker.dart';
import 'package:together/features/chat/chat_controller.dart';
import 'package:together/features/chat/supabase_chat_api.dart';
import 'package:together/features/chat/voice/voice_recording.dart';
import 'package:together/features/daily_question/daily_question_controller.dart';
import 'package:together/features/dates/important_date.dart';
import 'package:together/features/diary/diary_controller.dart';
import 'package:together/features/location/location_controller.dart';
import 'package:together/features/location/shared_location.dart';
import 'package:together/features/memories/memories_api.dart';
import 'package:together/features/notifications/app_notifications_controller.dart';
import 'package:together/features/notifications/closed_app_news.dart';
import 'package:together/features/presence/presence_controller.dart';
import 'package:together/features/wishes/wish.dart';

import 'support.dart';

/// Runs the app's own server code for two pairs against a real server.
/// See `supabase/README.md`.
void main() {
  refuseRealServers();

  final aziz = Person('Aziz');
  final laylo = Person('Laylo');
  final bobur = Person('Bobur');
  final nodira = Person('Nodira');
  final everyone = [aziz, laylo, bobur, nodira];
  late String couple;
  late String otherCouple;

  setUpAll(() async {
    // In the app the translations do this.
    await initializeDateFormatting();
    await Future.wait([for (final person in everyone) person.join()]);
    couple = await pair(aziz, laylo);
    otherCouple = await pair(bobur, nodira);
  });
  tearDownAll(() async {
    await Future.wait([for (final person in everyone) person.leave()]);
  });

  test('sign-in, a wrong password and a new password', () async {
    final phone = Person('Aziz');
    addTearDown(phone.leave);
    await expectLater(
      phone.auth.signIn(aziz.email, 'boshqa-parol'),
      throwsA(isA<AuthException>()),
    );
    await phone.auth.signIn(aziz.email, aziz.password);
    expect(phone.id, aziz.id);

    final forgetful = Person('Nodira');
    addTearDown(forgetful.leave);
    await forgetful.auth.sendResetLink(nodira.email);
    final link = await openMailLink(nodira.email, subject: 'Reset');
    expect('$link', startsWith('together://login-callback'));
    await forgetful.client.auth.getSessionFromUrl(link);
    await forgetful.auth.changePassword('yangi-uzun-parol-2');
    final again = Person('Nodira');
    addTearDown(again.leave);
    await again.auth.signIn(nodira.email, 'yangi-uzun-parol-2');
    expect(again.id, nodira.id);
  });

  test('a profile and its photo reach the partner and nobody else', () async {
    expect((await aziz.session.loadMyProfile())['display_name'], 'Aziz');
    final first = await aziz.session.uploadAvatar(NewPhoto(png, 'a.png'));
    await aziz.session.saveProfile({'avatar_path': first, 'bio': 'Salom'});
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final second = await aziz.session.uploadAvatar(NewPhoto(png, 'b.png'));
    await aziz.session.saveProfile({'avatar_path': second});
    await aziz.session.removeOldAvatars({second});

    final seen = (await laylo.session.loadPair())!.partnerProfile;
    expect(seen['display_name'], 'Aziz');
    expect(seen['bio'], 'Salom');
    expect(seen['avatar_path'], second);
    expect(await opens(laylo, 'avatars', second), isTrue);
    expect(await opens(laylo, 'avatars', first), isFalse);
    expect(await opens(bobur, 'avatars', second), isFalse);
    expect(
      await bobur.client.from('profiles').select().eq('id', aziz.id),
      isEmpty,
    );
  });

  test('chat', () async {
    final mine = SupabaseChatApi(
      aziz.client,
      coupleId: couple,
      userId: aziz.id,
    );
    final theirs = SupabaseChatApi(
      laylo.client,
      coupleId: couple,
      userId: laylo.id,
    );
    final atMine = _Heard();
    final atTheirs = _Heard();
    final myLine = mine.connect(atMine);
    final theirLine = theirs.connect(atTheirs);
    addTearDown(myLine.close);
    addTearDown(theirLine.close);
    await _untilLive(aziz.client);
    await _untilLive(laylo.client);

    await waitFor('typing', () async {
      await myLine.sendTyping(true);
      return atTheirs.typing;
    });
    expect(atMine.typing, isFalse);

    final hello = await mine.sendText('Salom ☀️');
    await waitFor(
      'the text',
      () => atTheirs.stored[hello.id]?.text == 'Salom ☀️',
    );
    await theirs.markRead();
    await waitFor(
      'the read mark',
      () => atMine.stored[hello.id]?.isRead == true,
    );
    await theirs.setImportant(hello.id, true);
    await waitFor(
      'the star',
      () => atMine.stored[hello.id]?.isImportant == true,
    );
    expect((await mine.page(limit: 10, importantOnly: true)).map((m) => m.id), [
      hello.id,
    ]);

    final picture = await theirs.sendImage(png, 'rasm.png');
    await waitFor('the picture', () => atMine.stored.containsKey(picture.id));
    expect(await mine.download(picture.mediaPath!), png);
    expect(await opens(bobur, 'chat-attachments', picture.mediaPath!), isFalse);

    final sound = Uint8List.fromList(List.filled(2048, 7));
    final voice = await mine.sendVoice(
      VoiceNote(bytes: sound, duration: const Duration(milliseconds: 2300)),
    );
    await waitFor('the voice', () => atTheirs.stored.containsKey(voice.id));
    expect(atTheirs.stored[voice.id]!.duration.inMilliseconds, 2300);
    expect(await theirs.download(voice.mediaPath!), sound);

    // Older pages, and the other pair.
    final page = await theirs.page(limit: 2);
    expect(page.map((m) => m.id), [voice.id, picture.id]);
    expect(
      (await theirs.page(
        limit: 2,
        before: page.last.createdAt,
      )).map((m) => m.id),
      [hello.id],
    );
    final stranger = SupabaseChatApi(
      bobur.client,
      coupleId: couple,
      userId: bobur.id,
    );
    expect(await stranger.page(limit: 10), isEmpty);
    await expectLater(
      stranger.sendText('Men ham'),
      throwsA(isA<PostgrestException>()),
    );

    // Only the sender takes a message back.
    await expectLater(theirs.delete(voice), throwsStateError);
    await mine.delete(voice);
    await waitFor('the removal', () => atTheirs.removed.contains(voice.id));
    expect(await opens(laylo, 'chat-attachments', voice.mediaPath!), isFalse);
  });

  test('diary', () async {
    final mine = SupabaseDiaryApi(
      aziz.client,
      coupleId: couple,
      userId: aziz.id,
    );
    final theirs = SupabaseDiaryApi(
      laylo.client,
      coupleId: couple,
      userId: laylo.id,
    );
    final seen = <String, DiaryEntry>{};
    final gone = <String>{};
    addTearDown(
      theirs.listen((change) {
        switch (change) {
          case DiaryEntryStored(:final entry):
            seen[entry.id] = entry;
          case DiaryEntryRemoved(:final id):
            gone.add(id);
        }
      }),
    );
    await _untilLive(laylo.client);

    DiaryDraft draft(String title) => DiaryDraft(
      title: title,
      body: 'Bugun parkda yurdik.',
      date: DateTime(2026, 12, 25),
    );
    final entry = await mine.add(draft('Park'));
    await waitFor('the entry', () => seen[entry.id]?.title == 'Park');
    await mine.update(entry.id, draft('Qorli park'));
    await waitFor('the change', () => seen[entry.id]?.title == 'Qorli park');
    await expectLater(theirs.update(entry.id, draft('X')), throwsException);
    expect(
      await SupabaseDiaryApi(
        bobur.client,
        coupleId: couple,
        userId: bobur.id,
      ).load(offset: 0, limit: 10),
      isEmpty,
    );
    await mine.delete(entry.id);
    await waitFor('the removal', () => gone.contains(entry.id));
  });

  test('memories', () async {
    final mine = SupabaseMemoriesApi(
      aziz.client,
      coupleId: couple,
      userId: aziz.id,
    );
    final theirs = SupabaseMemoriesApi(
      laylo.client,
      coupleId: couple,
      userId: laylo.id,
    );
    var stored = 0;
    final gone = <Object?>{};
    addTearDown(theirs.listen(onStored: () => stored++, onDeleted: gone.add));
    await _untilLive(laylo.client);

    final memory = NewMemory(
      photo: NewPhoto(png, 'tog.png'),
      caption: 'Tog‘da',
      date: DateTime(2026, 12, 20),
    );
    await mine.add(memory);
    // The same one again, as after a lost answer.
    await mine.add(memory);
    await waitFor('the memory', () => stored > 0);
    final row = (await theirs.newest(10)).single;
    final path = '${row['image_url']}';
    expect(row['caption'], 'Tog‘da');
    expect(await opens(laylo, 'memories', path), isTrue);
    expect(await opens(bobur, 'memories', path), isFalse);

    await mine.setFavorite('${row['id']}', true);
    expect((await theirs.newest(10)).single['is_favorite'], isTrue);
    await expectLater(theirs.delete('${row['id']}', path), throwsStateError);
    await mine.delete('${row['id']}', path);
    await waitFor('the removal', () => gone.contains(row['id']));
    expect(await opens(laylo, 'memories', path), isFalse);

    // A photo whose memory was given up leaves no file behind.
    final wrong = NewMemory(
      photo: NewPhoto(png, 'x.png'),
      caption: 'x' * 5000,
      date: DateTime(2026, 12, 20),
    );
    await expectLater(mine.add(wrong), throwsA(isA<PostgrestException>()));
    await mine.giveUp(wrong);
    expect(
      await aziz.client.storage.from('memories').list(path: couple),
      isEmpty,
    );
  });

  test('dates and wishes', () async {
    final myDates = supabaseDates(
      aziz.client,
      coupleId: couple,
      userId: aziz.id,
    );
    final theirDates = supabaseDates(
      laylo.client,
      coupleId: couple,
      userId: laylo.id,
    );
    final myWishes = supabaseWishes(
      aziz.client,
      coupleId: couple,
      userId: aziz.id,
    );
    final theirWishes = supabaseWishes(
      laylo.client,
      coupleId: couple,
      userId: laylo.id,
    );
    final dates = <String, ImportantDate>{};
    final wishes = <String, Wish>{};
    addTearDown(
      theirDates.listen(
        onStored: (date) => dates[date.id] = date,
        onDeleted: dates.remove,
      ),
    );
    addTearDown(
      theirWishes.listen(
        onStored: (wish) => wishes[wish.id] = wish,
        onDeleted: wishes.remove,
      ),
    );
    await _untilLive(laylo.client);

    final date = await myDates.add(
      ImportantDate.values(
        title: 'Birinchi uchrashuv',
        kind: DateKind.values.first,
        date: DateTime(2025, 3, 8),
        repeats: true,
      ),
    );
    await waitFor(
      'the date',
      () => dates[date.id]?.date == DateTime(2025, 3, 8),
    );
    await theirDates.delete(date.id);
    expect(await myDates.load(), isEmpty);

    final wish = await myWishes.add({'title': 'Samarqandga borish'});
    await waitFor('the wish', () => wishes[wish.id]?.isDone == false);
    await theirWishes.update(wish.id, {'is_done': true});
    await waitFor('the tick', () => wishes[wish.id]?.isDone == true);
    expect((await myWishes.load()).single.isDone, isTrue);
    expect(
      await supabaseWishes(
        bobur.client,
        coupleId: couple,
        userId: bobur.id,
      ).load(),
      isEmpty,
    );
  });

  test('daily question: closed until both have written', () async {
    final mine = SupabaseDailyQuestionApi(aziz.client);
    final theirs = SupabaseDailyQuestionApi(laylo.client);
    final question = (await mine.today())!;
    expect((await theirs.today())!.uz, question.uz);
    await mine.answer(question.day, 'Choy');
    final waiting = (await theirs.today())!;
    expect(waiting.partnerAnswered, isTrue);
    expect(waiting.partnerAnswer, isNull);
    final open = await theirs.answer(question.day, 'Qahva');
    expect(open.partnerAnswer, 'Choy');
    expect((await mine.today())!.partnerAnswer, 'Qahva');
    expect(await mine.history(limit: 10), isEmpty, reason: 'past days only');
  });

  test('live location starts, moves and stops only for the partner', () async {
    final feed = SupabaseLocationFeed(laylo.client, couple);
    final places = <SharedLocation>[];
    var stopped = false;
    addTearDown(
      feed.listen(
        onMoved: places.add,
        onStopped: (id) => stopped |= id == aziz.id,
      ),
    );
    await _untilLive(laylo.client);

    Future<void> move(double latitude) => aziz.client.rpc<void>(
      'update_my_location',
      params: {'p_latitude': latitude, 'p_longitude': 69.24},
    );
    await expectLater(move(41.3), throwsA(isA<PostgrestException>()));
    await aziz.client.rpc<void>('start_my_location_sharing');
    await move(41.31);
    await waitFor(
      'the place',
      () => places.any((p) => p.point?.latitude == 41.31),
    );
    expect(await SupabaseLocationFeed(bobur.client, couple).load(), isEmpty);
    await aziz.client.rpc<void>('stop_my_location_sharing');
    await waitFor('the end', () => stopped);
    await expectLater(move(41.32), throwsA(isA<PostgrestException>()));
  });

  test('presence', () async {
    final theirs = SupabasePresenceApi(laylo.client);
    DateTime? seen;
    var gone = false;
    addTearDown(
      theirs.watch(
        coupleId: couple,
        partnerId: aziz.id,
        onSeen: (time) => seen = time,
        onGone: () => gone = true,
      ),
    );
    await _untilLive(laylo.client);
    final mine = SupabasePresenceApi(aziz.client);
    await mine.beat();
    await waitFor('the sign of life', () => seen != null);
    expect(await theirs.lastSeen(couple), contains(aziz.id));
    await mine.clear();
    await waitFor('going offline', () => gone);
  });

  test('news, also while the app is closed', () async {
    final server = await supabaseFeatures(laylo.client)();
    expect(server, isNotEmpty);

    final api = SupabaseAppNotificationsApi(laylo.client);
    await api.markRead(laylo.id, null);
    var rings = 0;
    addTearDown(api.watch(laylo.id, () => rings++));
    await _untilLive(laylo.client);
    final closed = SupabaseClosedNewsApi(laylo.client);
    final key = await closed.register(['message', 'thinking'], null);

    // The phone asks without anybody being signed in on that line.
    final phone = SupabaseClient(serverUrl, serverKey);
    addTearDown(phone.dispose);
    Future<List<Object?>> ask() async => List<Object?>.from(
      await phone.rpc<List<dynamic>>(
        'check_notifications',
        params: {'p_key': key},
      ),
    );
    expect(await ask(), isEmpty);
    await SupabaseChatApi(
      aziz.client,
      coupleId: couple,
      userId: aziz.id,
    ).sendText('Uydamisan?');
    await aziz.client.rpc<void>('send_thinking_of_you');
    await waitFor('the bell', () => rings >= 2);
    final news = await ask();
    expect('$news', allOf(contains('message'), contains('thinking')));
    expect('$news', isNot(contains('Uydamisan')));
    expect(await ask(), isEmpty, reason: 'told once');
    expect(
      (await api.fetch(laylo.id)).where((news) => !news.isRead),
      isNotEmpty,
    );
    await api.markRead(laylo.id, null);
    expect((await api.fetch(laylo.id)).where((news) => !news.isRead), isEmpty);
    await closed.remove(key);
  });

  test('ending a pair, leaving it and starting a new one', () async {
    final his = SupabaseChatApi(
      bobur.client,
      coupleId: otherCouple,
      userId: bobur.id,
    );
    final hers = SupabaseMemoriesApi(
      nodira.client,
      coupleId: otherCouple,
      userId: nodira.id,
    );
    await his.sendImage(png, 'a.png');
    await hers.add(
      NewMemory(
        photo: NewPhoto(png, 'b.png'),
        caption: '',
        date: DateTime(2026, 12, 1),
      ),
    );

    expect(
      await bobur.client.rpc<dynamic>('request_pair_disconnect'),
      isNot(true),
    );
    expect(
      await bobur.pairing.isPaired(),
      isTrue,
      reason: 'one yes ends nothing',
    );
    expect(await nodira.client.rpc<dynamic>('request_pair_disconnect'), true);
    expect(await bobur.pairing.isPaired(), isFalse);
    expect(await nodira.pairing.isPaired(), isFalse);

    final left = (await bobur.session.loadEndedPair())!;
    expect(left.files, hasLength(1));
    await bobur.session.leaveEndedPair();
    expect(await bobur.session.loadEndedPair(), isNull);
    expect((await nodira.session.loadEndedPair())!.partnerLeft, isTrue);
    await nodira.session.leaveEndedPair();
    expect(await nodira.session.loadEndedPair(), isNull);

    final fresh = await pair(nodira, bobur);
    expect(fresh, isNot(otherCouple));
    expect(
      await SupabaseChatApi(
        bobur.client,
        coupleId: fresh,
        userId: bobur.id,
      ).page(limit: 10),
      isEmpty,
    );
  });
}

/// The server says "subscribed" a little before it sends the first change.
Future<void> _untilLive(SupabaseClient client) async {
  await waitFor(
    'the live connection',
    // ignore: invalid_use_of_internal_member
    () => client.getChannels().every((channel) => channel.isJoined),
  );
  await Future<void>.delayed(const Duration(milliseconds: 1500));
}

class _Heard implements ChatEvents {
  final stored = <String, ChatMessage>{};
  final removed = <String>{};
  bool typing = false;

  @override
  void onMessage(ChatMessage message) => stored[message.id] = message;

  @override
  void onRemoved(String id) => removed.add(id);

  @override
  void onPartnerTyping(bool typing) => this.typing |= typing;
}
