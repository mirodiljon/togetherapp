import 'dart:async';
import 'dart:typed_data';

import 'package:together/features/chat/voice/voice_player.dart';
import 'package:together/features/chat/voice/voice_recording.dart';

class FakeVoiceRecorder implements VoiceRecorder {
  final _interrupted = StreamController<void>.broadcast();
  final List<String> calls = [];
  bool isAllowed = true;
  bool failStart = false;
  bool failStop = false;

  void interrupt() => _interrupted.add(null);

  @override
  Future<bool> allowed() async => isAllowed;

  @override
  Future<void> start() async {
    if (failStart) throw StateError('busy');
    calls.add('start');
  }

  @override
  Future<double> level() async => 0.5;

  @override
  Stream<void> get interrupted => _interrupted.stream;

  @override
  Future<Uint8List> stop() async {
    calls.add('stop');
    if (failStop) throw StateError('no file');
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<void> cancel() async => calls.add('cancel');

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    await _interrupted.close();
  }
}

class FakeVoiceOutput implements VoiceOutput {
  final positions = StreamController<Duration>.broadcast();
  final ends = StreamController<void>.broadcast();
  final List<String> calls = [];
  bool failPlay = false;

  @override
  Stream<Duration> get position => positions.stream;

  @override
  Stream<void> get ended => ends.stream;

  @override
  Future<void> play(Uint8List bytes) async {
    if (failPlay) throw StateError('unknown format');
    calls.add('play ${String.fromCharCodes(bytes)}');
  }

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<void> seek(Duration position) async =>
      calls.add('seek ${position.inSeconds}');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> dispose() async {
    await positions.close();
    await ends.close();
  }
}
