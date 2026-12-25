import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// The loudspeaker. Tests replace it.
abstract interface class VoiceOutput {
  Stream<Duration> get position;
  Stream<void> get ended;
  Future<void> play(Uint8List bytes);
  Future<void> pause();
  Future<void> resume();
  Future<void> seek(Duration position);
  Future<void> stop();
  Future<void> dispose();
}

/// Plays one voice message at a time.
class VoicePlayer extends ChangeNotifier {
  VoicePlayer(this._output, {this.keepAwake}) {
    _position = _output.position.listen((position) {
      if (_id == null) return;
      _at = position;
      _notify();
    });
    _ended = _output.ended.listen((_) => _clear());
  }

  final VoiceOutput _output;
  final Future<void> Function(bool awake)? keepAwake;
  late final StreamSubscription<Duration> _position;
  late final StreamSubscription<void> _ended;

  String? _id;
  Duration _at = Duration.zero;
  bool _loading = false;
  bool _playing = false;
  bool _disposed = false;

  bool isCurrent(String id) => _id == id;
  bool isLoading(String id) => _id == id && _loading;
  bool isPlaying(String id) => _id == id && _playing;
  Duration positionOf(String id) => _id == id ? _at : Duration.zero;

  /// Plays, pauses or goes on. Throws when the recording can't be played.
  Future<void> toggle(String id, Future<Uint8List> Function() load) async {
    if (_id == id) {
      if (_loading) return;
      return _playing ? pause() : _resume();
    }
    await stop();
    _id = id;
    _loading = true;
    _notify();
    try {
      final bytes = await load();
      // Something else was started, or the chat was left meanwhile.
      if (_disposed || _id != id) return;
      _setPlaying(true);
      await _output.play(bytes);
      if (_id != id) return;
      _loading = false;
      _notify();
    } catch (_) {
      if (_id == id) _clear();
      rethrow;
    }
  }

  Future<void> _resume() async {
    _setPlaying(true);
    _notify();
    await _output.resume();
  }

  Future<void> pause() async {
    if (_loading) return stop();
    if (!_playing) return;
    _setPlaying(false);
    _notify();
    await _output.pause();
  }

  Future<void> seek(String id, Duration position) async {
    if (_id != id || _loading) return;
    _at = position;
    _notify();
    await _output.seek(position);
  }

  Future<void> stop() async {
    if (_id == null) return;
    _clear();
    await _output.stop();
  }

  void _setPlaying(bool playing) {
    if (playing == _playing) return;
    _playing = playing;
    unawaited(keepAwake?.call(playing));
  }

  void _clear() {
    _id = null;
    _loading = false;
    _at = Duration.zero;
    _setPlaying(false);
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _setPlaying(false);
    unawaited(_position.cancel());
    unawaited(_ended.cancel());
    unawaited(_output.dispose());
    super.dispose();
  }
}

class PhoneVoiceOutput implements VoiceOutput {
  /// Made when the first message is played.
  AudioPlayer? _made;
  final _position = StreamController<Duration>.broadcast();
  final _ended = StreamController<void>.broadcast();
  final List<StreamSubscription<void>> _subscriptions = [];

  Future<AudioPlayer> _player() async {
    final made = _made;
    if (made != null) return made;
    final player = _made = AudioPlayer();
    player.positionUpdater = TimerPositionUpdater(
      interval: const Duration(milliseconds: 200),
      getPosition: player.getCurrentPosition,
    );
    _subscriptions
      ..add(player.onPositionChanged.listen(_position.add))
      ..add(player.onPlayerComplete.listen(_ended.add));
    // Music stops while somebody speaks and goes on afterwards.
    await player.setAudioContext(
      AudioContext(
        android: const AudioContextAndroid(
          contentType: AndroidContentType.speech,
          audioFocus: AndroidAudioFocus.gainTransient,
        ),
      ),
    );
    return player;
  }

  @override
  Stream<Duration> get position => _position.stream;

  @override
  Stream<void> get ended => _ended.stream;

  @override
  Future<void> play(Uint8List bytes) async =>
      (await _player()).play(BytesSource(bytes, mimeType: 'audio/mp4'));

  @override
  Future<void> pause() async => _made?.pause();

  @override
  Future<void> resume() async => _made?.resume();

  @override
  Future<void> seek(Duration position) async => _made?.seek(position);

  @override
  Future<void> stop() async => _made?.stop();

  @override
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _position.close();
    await _ended.close();
    await _made?.dispose();
  }
}
