import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:record/record.dart';

/// A finished recording.
@immutable
class VoiceNote {
  const VoiceNote({required this.bytes, required this.duration});

  final Uint8List bytes;
  final Duration duration;
}

/// The microphone. Tests replace it.
abstract interface class VoiceRecorder {
  /// Asks the person when they were not asked before.
  Future<bool> allowed();
  Future<void> start();

  /// From 0, silence, to 1.
  Future<double> level();

  /// Something else took the microphone, like a phone call.
  Stream<void> get interrupted;
  Future<Uint8List> stop();
  Future<void> cancel();
  Future<void> dispose();
}

enum VoiceState { idle, recording, ready }

/// One voice message, from the first tap on the microphone until it is sent.
class VoiceRecording extends ChangeNotifier {
  VoiceRecording(
    this._recorder, {
    this.keepAwake,
    this.maxLength = const Duration(minutes: 2),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _interrupted = _recorder.interrupted.listen((_) => unawaited(hold()));
  }

  /// Shorter than this is a slip of the finger.
  static const minLength = Duration(seconds: 1);
  static const _tick = Duration(milliseconds: 100);
  static const _shownLevels = 28;

  final VoiceRecorder _recorder;

  /// Keeps the screen on: Android closes the microphone when the phone sleeps.
  final Future<void> Function(bool awake)? keepAwake;
  final Duration maxLength;
  final DateTime Function() _now;

  late final StreamSubscription<void> _interrupted;
  Timer? _timer;
  DateTime? _startedAt;
  VoiceState _state = VoiceState.idle;
  VoiceNote? _note;
  Duration _elapsed = Duration.zero;
  List<double> _levels = const [];
  bool _busy = false;
  bool _disposed = false;

  VoiceState get state => _state;
  Duration get elapsed => _elapsed;

  /// The last moments of sound, oldest first.
  List<double> get levels => _levels;

  /// False when the person doesn't let the app use the microphone.
  Future<bool> start() async {
    if (_busy || _state != VoiceState.idle) return true;
    _busy = true;
    try {
      if (!await _recorder.allowed()) return false;
      if (_disposed) return true;
      await _recorder.start();
      _startedAt = _now();
      _elapsed = Duration.zero;
      _levels = const [];
      _state = VoiceState.recording;
      _timer = Timer.periodic(_tick, (_) => unawaited(_onTick()));
      unawaited(keepAwake?.call(true));
      _notify();
      return true;
    } finally {
      _busy = false;
    }
  }

  Future<void> _onTick() async {
    final startedAt = _startedAt;
    if (_state != VoiceState.recording || startedAt == null) return;
    _elapsed = _now().difference(startedAt);
    if (_elapsed >= maxLength) {
      _elapsed = maxLength;
      return hold();
    }
    _notify();
    try {
      final level = await _recorder.level();
      if (_state != VoiceState.recording) return;
      final levels = [..._levels, level];
      _levels = levels.length > _shownLevels ? levels.sublist(1) : levels;
    } catch (error) {
      if (kDebugMode) debugPrint('Voice level: $error');
    }
  }

  /// Ends the recording and keeps it, ready to be sent.
  Future<void> hold() async {
    if (_state != VoiceState.recording || _busy) return;
    _busy = true;
    final startedAt = _startedAt;
    if (startedAt != null) {
      final length = _now().difference(startedAt);
      _elapsed = length > maxLength ? maxLength : length;
    }
    _endTicking();
    try {
      final bytes = await _recorder.stop();
      if (_elapsed < minLength || bytes.isEmpty) {
        _reset();
      } else {
        _note = VoiceNote(bytes: bytes, duration: _elapsed);
        _state = VoiceState.ready;
      }
    } catch (error) {
      if (kDebugMode) debugPrint('Voice recording: $error');
      _reset();
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Ends the recording and hands it over. Null when there is nothing to send.
  Future<VoiceNote?> finish() async {
    await hold();
    final note = _note;
    if (note == null) return null;
    _reset();
    _notify();
    return note;
  }

  Future<void> cancel() async {
    if (_state == VoiceState.idle || _busy) return;
    final wasRecording = _state == VoiceState.recording;
    _endTicking();
    _reset();
    _notify();
    if (!wasRecording) return;
    _busy = true;
    try {
      await _recorder.cancel();
    } catch (error) {
      if (kDebugMode) debugPrint('Voice recording: $error');
    } finally {
      _busy = false;
    }
  }

  void _endTicking() {
    _timer?.cancel();
    _timer = null;
    unawaited(keepAwake?.call(false));
  }

  void _reset() {
    _state = VoiceState.idle;
    _note = null;
    _elapsed = Duration.zero;
    _levels = const [];
    _startedAt = null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (_state == VoiceState.recording) _endTicking();
    unawaited(_interrupted.cancel());
    unawaited(_recorder.dispose());
    super.dispose();
  }
}

/// Records small files: about 4 KB for every second.
class PhoneVoiceRecorder implements VoiceRecorder {
  static const _config = RecordConfig(
    bitRate: 32000,
    sampleRate: 22050,
    numChannels: 1,
    noiseSuppress: true,
  );

  /// Made at the first recording, so a chat without one costs nothing.
  AudioRecorder? _made;
  StreamSubscription<RecordState>? _states;
  final _interrupted = StreamController<void>.broadcast();
  Directory? _folder;

  AudioRecorder get _recorder {
    final made = _made;
    if (made != null) return made;
    final recorder = _made = AudioRecorder();
    // The package pauses by itself when a call comes or a headset goes away.
    _states = recorder.onStateChanged().listen((state) {
      if (state == RecordState.pause) _interrupted.add(null);
    }, onError: (Object _) => _interrupted.add(null));
    return recorder;
  }

  @override
  Stream<void> get interrupted => _interrupted.stream;

  @override
  Future<bool> allowed() => _recorder.hasPermission();

  @override
  Future<void> start() async {
    // A browser keeps the sound itself and gives its address afterwards.
    if (kIsWeb) return _recorder.start(_config, path: '');
    final folder = _folder = await Directory.systemTemp.createTemp('voice');
    try {
      await _recorder.start(_config, path: '${folder.path}/voice.m4a');
    } catch (_) {
      await _removeFolder();
      rethrow;
    }
  }

  @override
  Future<double> level() async {
    final loudness = (await _recorder.getAmplitude()).current;
    // Speech is between -45 and -5 decibels on most phones.
    return ((loudness + 45) / 40).clamp(0.0, 1.0);
  }

  @override
  Future<Uint8List> stop() async {
    try {
      final path = await _recorder.stop();
      return path == null ? Uint8List(0) : await XFile(path).readAsBytes();
    } finally {
      await _removeFolder();
    }
  }

  @override
  Future<void> cancel() async {
    try {
      await _recorder.cancel();
    } finally {
      await _removeFolder();
    }
  }

  /// Nothing that was said may stay behind on the phone.
  Future<void> _removeFolder() async {
    final folder = _folder;
    _folder = null;
    if (folder != null && folder.existsSync()) {
      await folder.delete(recursive: true);
    }
  }

  @override
  Future<void> dispose() async {
    await _states?.cancel();
    await _interrupted.close();
    await _made?.dispose();
    await _removeFolder();
  }
}
