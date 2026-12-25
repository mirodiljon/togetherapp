import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/chat/voice/voice_player.dart';
import 'package:together/features/chat/voice/voice_recording.dart';

import 'fake_voice.dart';

void main() {
  group('recording', () {
    late FakeVoiceRecorder recorder;
    late VoiceRecording recording;
    late DateTime now;
    late List<bool> awake;

    setUp(() {
      now = DateTime(2026, 12, 25, 12);
      awake = [];
      recorder = FakeVoiceRecorder();
      recording = VoiceRecording(
        recorder,
        keepAwake: (value) async => awake.add(value),
        maxLength: const Duration(seconds: 30),
        now: () => now,
      );
      addTearDown(recording.dispose);
    });

    void speak(int seconds) => now = now.add(Duration(seconds: seconds));

    test('hands over what was said and how long it took', () async {
      expect(await recording.start(), isTrue);
      expect(recording.state, VoiceState.recording);
      speak(7);
      final note = await recording.finish();
      expect(note!.duration, const Duration(seconds: 7));
      expect(note.bytes, [1, 2, 3]);
      expect(recording.state, VoiceState.idle);
      expect(awake, [true, false]);
    });

    test('a slip of the finger is not a message', () async {
      await recording.start();
      now = now.add(const Duration(milliseconds: 400));
      expect(await recording.finish(), isNull);
      expect(recording.state, VoiceState.idle);
      expect(recorder.calls, ['start', 'stop']);
    });

    test('a phone call ends the recording but does not lose it', () async {
      await recording.start();
      speak(5);
      recorder.interrupt();
      await pumpEventQueue();
      expect(recording.state, VoiceState.ready);
      expect(awake, [true, false]);
      speak(60);
      expect((await recording.finish())!.duration, const Duration(seconds: 5));
    });

    testWidgets('stops by itself at the longest length', (tester) async {
      await recording.start();
      speak(29);
      await tester.pump(const Duration(milliseconds: 100));
      expect(recording.state, VoiceState.recording);
      expect(recording.elapsed, const Duration(seconds: 29));
      expect(recording.levels, isNotEmpty);
      speak(4);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(recording.state, VoiceState.ready);
      expect(recording.elapsed, const Duration(seconds: 30));
    });

    test('without permission nothing starts', () async {
      recorder.isAllowed = false;
      expect(await recording.start(), isFalse);
      expect(recording.state, VoiceState.idle);
      expect(recorder.calls, isEmpty);
      expect(awake, isEmpty);
    });

    test('can be started again after the microphone was busy', () async {
      recorder.failStart = true;
      await expectLater(recording.start(), throwsStateError);
      expect(recording.state, VoiceState.idle);
      recorder.failStart = false;
      expect(await recording.start(), isTrue);
      expect(recording.state, VoiceState.recording);
    });

    test('a thrown away recording is gone', () async {
      await recording.start();
      speak(5);
      await recording.cancel();
      expect(recorder.calls, ['start', 'cancel']);
      expect(await recording.finish(), isNull);

      await recording.start();
      speak(5);
      await recording.hold();
      await recording.cancel();
      expect(recording.state, VoiceState.idle);
      expect(await recording.finish(), isNull);
    });

    test('a file that can’t be read leaves the chat usable', () async {
      recorder.failStop = true;
      await recording.start();
      speak(5);
      expect(await recording.finish(), isNull);
      expect(recording.state, VoiceState.idle);
    });
  });

  group('player', () {
    late FakeVoiceOutput output;
    late VoicePlayer player;
    late List<bool> awake;

    Future<Uint8List> sound(String name) async =>
        Uint8List.fromList(name.codeUnits);

    setUp(() {
      awake = [];
      output = FakeVoiceOutput();
      player = VoicePlayer(
        output,
        keepAwake: (value) async => awake.add(value),
      );
      addTearDown(player.dispose);
    });

    test('plays, pauses and goes on', () async {
      await player.toggle('a', () => sound('a'));
      expect(player.isPlaying('a'), isTrue);
      output.positions.add(const Duration(seconds: 3));
      await pumpEventQueue();
      await player.toggle('a', () => sound('a'));
      expect(player.isPlaying('a'), isFalse);
      expect(player.positionOf('a'), const Duration(seconds: 3));
      await player.toggle('a', () => sound('a'));
      expect(output.calls, ['play a', 'pause', 'resume']);
      expect(awake, [true, false, true]);
    });

    test('only one message plays at a time', () async {
      await player.toggle('a', () => sound('a'));
      await player.toggle('b', () => sound('b'));
      expect(player.isPlaying('a'), isFalse);
      expect(player.isPlaying('b'), isTrue);
      expect(output.calls, ['play a', 'stop', 'play b']);
    });

    test('a slow download does not play over a newer choice', () async {
      final slow = Completer<Uint8List>();
      final first = player.toggle('a', () => slow.future);
      await pumpEventQueue();
      expect(player.isLoading('a'), isTrue);
      await player.toggle('b', () => sound('b'));
      slow.complete(await sound('a'));
      await first;
      expect(output.calls, ['stop', 'play b']);
      expect(player.isPlaying('b'), isTrue);
    });

    test('leaving the chat during a download plays nothing', () async {
      final slow = Completer<Uint8List>();
      final first = player.toggle('a', () => slow.future);
      await pumpEventQueue();
      await player.pause();
      slow.complete(await sound('a'));
      await first;
      expect(output.calls, isNot(contains('play a')));
      expect(player.isCurrent('a'), isFalse);
    });

    test('goes back to the start at the end', () async {
      await player.toggle('a', () => sound('a'));
      output.positions.add(const Duration(seconds: 3));
      output.ends.add(null);
      await pumpEventQueue();
      expect(player.isCurrent('a'), isFalse);
      expect(player.positionOf('a'), Duration.zero);
      expect(awake, [true, false]);
    });

    test(
      'a file that can’t be played says so and can be tried again',
      () async {
        output.failPlay = true;
        await expectLater(
          player.toggle('a', () => sound('a')),
          throwsStateError,
        );
        expect(player.isCurrent('a'), isFalse);
        expect(awake.last, isFalse);
        output.failPlay = false;
        await player.toggle('a', () => sound('a'));
        expect(player.isPlaying('a'), isTrue);
      },
    );
  });
}
