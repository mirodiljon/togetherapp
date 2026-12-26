import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/presence/presence_controller.dart';

class FakePresenceApi implements PresenceApi {
  final Map<String, DateTime> rows = {};
  int beats = 0;
  int clears = 0;
  int watches = 0;
  int unwatches = 0;
  bool offline = false;
  bool paired = true;
  late ValueChanged<DateTime?> onSeen;
  late VoidCallback onGone;

  @override
  Future<bool> beat() async {
    if (offline) throw StateError('no network');
    beats++;
    return paired;
  }

  @override
  Future<void> clear() async => clears++;

  @override
  Future<Map<String, DateTime>> lastSeen(String coupleId) async {
    if (offline) throw StateError('no network');
    return Map.of(rows);
  }

  @override
  Future<void> Function() watch({
    required String coupleId,
    required String partnerId,
    required ValueChanged<DateTime?> onSeen,
    required VoidCallback onGone,
  }) {
    watches++;
    this.onSeen = onSeen;
    this.onGone = onGone;
    return () async => unwatches++;
  }
}

void main() {
  late FakePresenceApi api;
  late DateTime now;
  late PresenceController presence;
  late int ended;

  setUp(() {
    api = FakePresenceApi();
    now = DateTime.utc(2026, 12, 25, 12);
    ended = 0;
    presence = PresenceController(
      api,
      onPairEnded: () => ended++,
      now: () => now,
    );
  });
  tearDown(() => presence.dispose());

  void pair() =>
      presence.setPair(coupleId: 'c', partnerId: 'partner', myId: 'me');

  test('does nothing without a pair', () async {
    presence.resume();
    await pumpEventQueue();
    expect(api.beats, 0);
    expect(api.watches, 0);
    expect(presence.partnerOnline, isFalse);
  });

  test('tells the app when the partner ended the pair', () async {
    api.rows['partner'] = now;
    presence.resume();
    pair();
    await pumpEventQueue();
    expect(ended, 0);

    api.offline = true;
    await presence.tick();
    expect(ended, 0, reason: 'no connection is not an ended pair');

    api
      ..offline = false
      ..paired = false;
    await presence.tick();
    expect(ended, 1);
    expect(presence.partnerOnline, isFalse);
  });

  test('starts by itself when a pair appears while the app is open', () async {
    presence.resume();
    pair();
    await pumpEventQueue();
    expect(api.beats, 1);
    expect(api.watches, 1);
  });

  test('a phone with a wrong clock still gets the right answer', () async {
    final server = now.add(const Duration(hours: 3));
    api.rows['me'] = server;
    api.rows['partner'] = server.subtract(const Duration(seconds: 20));
    pair();
    presence.resume();
    await pumpEventQueue();
    expect(presence.partnerOnline, isTrue);
    expect(presence.partnerSeenAt, now.subtract(const Duration(seconds: 20)));
  });

  test('an old mark means offline', () async {
    api.rows['me'] = now;
    api.rows['partner'] = now.subtract(const Duration(minutes: 5));
    pair();
    presence.resume();
    await pumpEventQueue();
    expect(presence.partnerOnline, isFalse);
    expect(presence.partnerSeenAt, now.subtract(const Duration(minutes: 5)));
  });

  test('goes offline when the marks stop coming', () async {
    pair();
    presence.resume();
    await pumpEventQueue();
    api.onSeen(now);
    expect(presence.partnerOnline, isTrue);

    api.rows['me'] = api.rows['partner'] = now;
    now = now.add(const Duration(seconds: 80));
    api.rows['me'] = now;
    await presence.tick();
    expect(presence.partnerOnline, isFalse);
  });

  test('the network failing does not keep somebody online for ever', () async {
    pair();
    presence.resume();
    await pumpEventQueue();
    api.onSeen(now);
    api.offline = true;
    now = now.add(const Duration(seconds: 80));
    await presence.tick();
    expect(presence.partnerOnline, isFalse);
  });

  test('leaving the app says so at once and stops listening', () async {
    pair();
    presence.resume();
    await pumpEventQueue();
    presence.pause();
    await pumpEventQueue();
    expect(api.clears, 1);
    expect(api.unwatches, 1);

    presence.pause();
    expect(api.clears, 1);
  });

  test('a new pair does not inherit the old one', () async {
    pair();
    presence.resume();
    await pumpEventQueue();
    api.onSeen(now);
    presence.setPair();
    expect(presence.partnerOnline, isFalse);
    expect(presence.partnerSeenAt, isNull);
    expect(presence.partnerOpenAt.value, isNull);
    await pumpEventQueue();
    expect(api.unwatches, 1);
  });

  test('the partner closing the app shows straight away', () async {
    pair();
    presence.resume();
    await pumpEventQueue();
    api.onSeen(now);
    api.onGone();
    expect(presence.partnerOnline, isFalse);
  });
}
