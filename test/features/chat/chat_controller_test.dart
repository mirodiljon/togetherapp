import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:together/core/media_files.dart';
import 'package:together/features/chat/chat_controller.dart';
import 'package:together/features/chat/voice/voice_recording.dart';

import 'fake_chat_api.dart';

void main() {
  late FakeChatApi api;
  late ChatController chat;

  ChatController build({int pageSize = 3}) => ChatController(
    api,
    userId: 'me',
    pageSize: pageSize,
    now: () => FakeChatApi.noon,
  );

  Future<void> settle() => pumpEventQueue();

  List<String> texts() => [for (final m in chat.messages) m.text];

  setUp(() {
    api = FakeChatApi();
    chat = build();
  });
  tearDown(() => chat.dispose());

  test('shows the newest page first and loads older ones on demand', () async {
    for (var i = 0; i < 7; i++) {
      api.store('m$i', from: 'partner', minutesAgo: 60 - i);
    }
    chat.start();
    await settle();
    expect(texts(), ['m6', 'm5', 'm4']);
    expect(chat.hasMore, isTrue);

    await chat.loadOlder();
    expect(texts(), ['m6', 'm5', 'm4', 'm3', 'm2', 'm1']);
    await chat.loadOlder();
    expect(texts().last, 'm0');
    expect(chat.hasMore, isFalse);
  });

  test('marks as read only while the chat is on the screen', () async {
    api.store('hello', from: 'partner');
    chat.start();
    await settle();
    expect(api.markReadCalls, 0);

    chat.setVisible(true);
    await settle();
    expect(api.markReadCalls, 1);

    chat.setVisible(false);
    api.arrive(api.store('second', from: 'partner'));
    await settle();
    expect(api.markReadCalls, 1);
  });

  test('sends messages in the order they were written', () async {
    chat.start();
    await settle();
    api.sendGate = Completer();
    unawaited(chat.sendText('one'));
    unawaited(chat.sendText(' two '));
    await settle();
    expect(texts(), ['two', 'one']);
    expect(chat.messages.every((m) => m.state == MessageState.sending), isTrue);

    api.sendGate!.complete();
    await settle();
    expect(api.sent, ['one', 'two']);
    expect(texts(), ['two', 'one']);
    expect(chat.messages.every((m) => m.isStored), isTrue);
  });

  test('keeps a message that failed and sends it again', () async {
    chat.start();
    await settle();
    api.failSends = true;
    await chat.sendText('hi');
    expect(chat.messages.single.state, MessageState.failed);

    api.failSends = false;
    await chat.retry(chat.messages.single.id);
    expect(chat.messages.single.isStored, isTrue);
    expect(api.sent, ['hi']);
  });

  test('a failed message does not hold back the next one', () async {
    chat.start();
    await settle();
    api.failSends = true;
    unawaited(chat.sendText('lost'));
    await settle();
    api.failSends = false;
    await chat.sendText('next');
    expect(api.sent, ['next']);
    chat.discard(chat.messages.firstWhere((m) => m.text == 'lost').id);
    expect(texts(), ['next']);
  });

  test('its own message is not shown twice when Realtime is faster', () async {
    chat.start();
    await settle();
    api.sendGate = Completer();
    api.echoSends = true;
    unawaited(chat.sendText('hi'));
    await settle();
    expect(texts(), ['hi']);
    api.sendGate!.complete();
    await settle();
    expect(texts(), ['hi']);
  });

  group('voice messages', () {
    VoiceNote note(int seconds) => VoiceNote(
      bytes: Uint8List.fromList([1, 2, 3]),
      duration: Duration(seconds: seconds),
    );

    test('go out in line with the text and are not downloaded again', () async {
      chat.start();
      await settle();
      api.sendGate = Completer();
      api.echoSends = true;
      unawaited(chat.sendText('one'));
      unawaited(chat.sendVoice(note(4)));
      await settle();
      expect(chat.messages, hasLength(2));
      expect(chat.messages.first.isVoice, isTrue);
      expect(chat.messages.first.state, MessageState.sending);

      api.sendGate!.complete();
      await settle();
      expect(api.sent, ['one', 'voice 4']);
      expect(chat.messages, hasLength(2));
      expect(await chat.soundOf(chat.messages.first), [1, 2, 3]);
      expect(api.downloads, 0);
    });

    test('that failed are kept with their sound', () async {
      chat.start();
      await settle();
      api.failSends = true;
      await chat.sendVoice(note(4));
      expect(chat.messages.single.state, MessageState.failed);
      api.failSends = false;
      await chat.retry(chat.messages.single.id);
      expect(api.sent, ['voice 4']);
      expect(chat.messages.single.isStored, isTrue);
    });

    test('from the partner are downloaded once', () async {
      final theirs = api.storeVoice(from: 'partner');
      chat.start();
      await settle();
      api.failDownloads = true;
      await expectLater(chat.soundOf(theirs), throwsStateError);
      api.failDownloads = false;
      final first = await chat.soundOf(theirs);
      expect(await chat.soundOf(theirs), first);
      expect(api.downloads, 2);
    });

    test('read their length from the row', () {
      final message = ChatMessage.fromRow({
        'id': 'a',
        'sender_id': 'me',
        'created_at': '2026-12-25T12:00:00Z',
        'content': null,
        'media_type': 'audio',
        'media_url': 'couple/me/a.m4a',
        'media_duration_ms': 7300,
      });
      expect(message.isVoice, isTrue);
      expect(message.duration, const Duration(milliseconds: 7300));
    });

    test('reads when the partner saw it from the row', () {
      final message = ChatMessage.fromRow({
        'id': 'a',
        'sender_id': 'me',
        'created_at': '2026-12-25T12:00:00Z',
        'content': 'hi',
        'is_read': true,
        'read_at': '2026-12-25T12:05:00Z',
      });
      expect(message.isRead, isTrue);
      expect(message.readAt, isNotNull);
    });
  });

  test('the seen line marks only my newest read message', () async {
    api.store(
      'old of mine',
      from: 'me',
      minutesAgo: 30,
      readAt: FakeChatApi.noon,
    );
    final newer = api.store(
      'newer of mine',
      from: 'me',
      minutesAgo: 10,
      readAt: FakeChatApi.noon,
    );
    api.store('hi back', from: 'partner', minutesAgo: 5, read: true);
    chat.start();
    await settle();
    expect(chat.lastReadMineId, newer.id);
  });

  test('no seen line until the partner has read something of mine', () async {
    api.store('unseen', from: 'me', minutesAgo: 10);
    api.store('their read one', from: 'partner', minutesAgo: 5, read: true);
    chat.start();
    await settle();
    expect(chat.lastReadMineId, isNull);
  });

  test('delivered means the partner had the app open afterwards', () async {
    final message = api.store('hi', from: 'me', minutesAgo: 10);
    chat.start();
    await settle();
    expect(chat.isDelivered(message), isFalse);

    chat.setPartnerOpenAt(FakeChatApi.noon.subtract(const Duration(hours: 1)));
    expect(chat.isDelivered(message), isFalse);

    chat.setPartnerOpenAt(FakeChatApi.noon);
    expect(chat.isDelivered(message), isTrue);
  });

  test('important messages come from the whole chat', () async {
    api.store('old and important', from: 'me', minutesAgo: 900, star: true);
    for (var i = 0; i < 5; i++) {
      api.store('m$i', from: 'partner', minutesAgo: 60 - i);
    }
    chat.start();
    await settle();
    expect(texts(), isNot(contains('old and important')));

    await chat.setImportantOnly(true);
    expect(texts(), ['old and important']);

    await chat.setImportant(chat.messages.single, false);
    expect(texts(), isEmpty);
  });

  test('only own messages of the last five minutes can be deleted', () async {
    final fresh = api.store('fresh', from: 'me', minutesAgo: 4);
    final old = api.store('old', from: 'me', minutesAgo: 6);
    final theirs = api.store('theirs', from: 'partner', minutesAgo: 1);
    chat.start();
    await settle();
    expect(chat.canDelete(fresh), isTrue);
    expect(chat.canDelete(old), isFalse);
    expect(chat.canDelete(theirs), isFalse);

    await chat.delete(fresh);
    expect(texts(), ['theirs', 'old']);
  });

  test('a refused delete leaves the message in place', () async {
    final fresh = api.store('fresh', from: 'me', minutesAgo: 1);
    chat.start();
    await settle();
    api.refuseDeletes = true;
    await expectLater(chat.delete(fresh), throwsStateError);
    expect(texts(), ['fresh']);
    expect(chat.isDeleting(fresh.id), isFalse);
  });

  test('catches up after sleep, also with what was deleted', () async {
    final gone = api.store('gone', from: 'partner', minutesAgo: 9);
    api.store('stays', from: 'partner', minutesAgo: 8);
    chat.start();
    await settle();
    api.rows.remove(gone);
    api.store('new', from: 'partner', minutesAgo: 1);
    await chat.reload();
    expect(texts(), ['new', 'stays']);
  });

  test('leaves no hole after a long time away', () async {
    for (var i = 0; i < 3; i++) {
      api.store('before$i', from: 'partner', minutesAgo: 500 - i);
    }
    chat.start();
    await settle();
    for (var i = 0; i < 5; i++) {
      api.store('after$i', from: 'partner', minutesAgo: 50 - i);
    }
    await chat.reload();
    expect(texts(), ['after4', 'after3', 'after2']);
    expect(chat.hasMore, isTrue);
    await chat.loadOlder();
    expect(texts(), hasLength(6));
    expect(texts()[3], 'after1');
  });

  test('says that the first load failed and recovers', () async {
    api.failPages = true;
    chat.start();
    await settle();
    expect(chat.error, isNotNull);
    expect(chat.isFirstLoad, isFalse);
    api.failPages = false;
    api.store('hello', from: 'partner');
    await chat.reload();
    expect(chat.error, isNull);
    expect(texts(), ['hello']);
  });

  test('tells the partner about typing once, and when it ends', () async {
    chat.start();
    await settle();
    chat
      ..textChanged('h')
      ..textChanged('he')
      ..textChanged('');
    await settle();
    expect(api.typing, [true, false]);
  });

  test('reuses a picture link and asks again after a failure', () async {
    chat.start();
    await settle();
    expect(await chat.linkFor('a'), 'https://files/a');
    await chat.linkFor('a');
    expect(api.linkCalls, 1);
    api.failLinks = true;
    expect(await chat.linkFor('b'), isNull);
    api.failLinks = false;
    expect(await chat.linkFor('b'), 'https://files/b');
  });

  test('names pictures the way the storage rules expect', () {
    ({String contentType, String path}) target(String name) =>
        coupleMediaTarget(
          coupleId: 'c',
          userId: 'u',
          fileName: name,
          now: DateTime.fromMillisecondsSinceEpoch(42),
        );
    expect(target('Photo.PNG'), (path: 'c/u_42.png', contentType: 'image/png'));
    expect(target('noext').path, 'c/u_42.jpg');
    expect(target('evil.exe').contentType, 'image/jpeg');
  });
}
