import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Where the voice link stands.
enum VoicePeerState { connecting, connected, closed, failed }

/// One end of the voice link. The controller talks to this, never to WebRTC
/// directly, so a fake can stand in for it in tests.
abstract interface class VoicePeer {
  /// Turns on the microphone and makes the connection ready. Throws if the
  /// person refuses the microphone.
  Future<void> open();

  /// The caller's side: make the first description to send.
  Future<Map<String, dynamic>> createOffer();

  /// Take in the other side's offer or answer.
  Future<void> setRemote(Map<String, dynamic> sdp);

  /// The person being called: make the reply description.
  Future<Map<String, dynamic>> createAnswer();

  /// Take in a piece of the other side's network path.
  Future<void> addRemoteIce(Map<String, dynamic> candidate);

  /// Called with each piece of this side's path as it is found.
  void onLocalIce(void Function(Map<String, dynamic> candidate) cb);

  void onStateChanged(void Function(VoicePeerState state) cb);

  /// Silences or unsilences this phone's microphone.
  void setMuted(bool muted);

  /// Sends the sound to the loudspeaker instead of the earpiece.
  Future<void> setSpeaker(bool on);

  Future<void> close();
}

/// Makes a fresh voice end for each call.
typedef VoicePeerFactory = VoicePeer Function();

/// The real voice link, over WebRTC. Audio only: it carries no video and shows
/// nothing on the screen, and the partner's voice plays by itself once the two
/// sides connect.
class WebRtcVoicePeer implements VoicePeer {
  WebRtcVoicePeer();

  static const _config = <String, dynamic>{
    'iceServers': [
      {
        'urls': [
          'stun:stun.l.google.com:19302',
          'stun:stun1.l.google.com:19302',
        ],
      },
    ],
    'sdpSemantics': 'unified-plan',
  };

  RTCPeerConnection? _pc;
  MediaStream? _local;
  MediaStream? _remote;
  bool _remoteSet = false;
  final List<RTCIceCandidate> _pendingRemote = [];

  void Function(Map<String, dynamic>)? _onLocalIce;
  void Function(VoicePeerState)? _onState;
  bool _ended = false;

  @override
  Future<void> open() async {
    final pc = await createPeerConnection(_config);
    _pc = pc;

    _local = await navigator.mediaDevices.getUserMedia(const {
      'audio': true,
      'video': false,
    });
    for (final track in _local!.getAudioTracks()) {
      await pc.addTrack(track, _local!);
    }

    pc.onIceCandidate = (candidate) {
      final c = candidate.candidate;
      if (c == null || c.isEmpty) return;
      _onLocalIce?.call({
        'candidate': c,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
    };

    pc.onTrack = (event) {
      if (event.streams.isNotEmpty) _remote = event.streams.first;
    };

    pc.onConnectionState = (state) {
      switch (state) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          _emit(VoicePeerState.connected);
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          _emit(VoicePeerState.failed);
        case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          _emit(VoicePeerState.closed);
        default:
          break;
      }
    };
  }

  void _emit(VoicePeerState state) {
    if (_ended && state != VoicePeerState.closed) return;
    _onState?.call(state);
  }

  @override
  Future<Map<String, dynamic>> createOffer() async {
    final pc = _pc!;
    final offer = await pc.createOffer({});
    await pc.setLocalDescription(offer);
    return {'sdp': offer.sdp, 'type': offer.type};
  }

  @override
  Future<void> setRemote(Map<String, dynamic> sdp) async {
    final pc = _pc!;
    await pc.setRemoteDescription(
      RTCSessionDescription(sdp['sdp'] as String?, sdp['type'] as String?),
    );
    _remoteSet = true;
    for (final c in _pendingRemote) {
      await pc.addCandidate(c);
    }
    _pendingRemote.clear();
  }

  @override
  Future<Map<String, dynamic>> createAnswer() async {
    final pc = _pc!;
    final answer = await pc.createAnswer({});
    await pc.setLocalDescription(answer);
    return {'sdp': answer.sdp, 'type': answer.type};
  }

  @override
  Future<void> addRemoteIce(Map<String, dynamic> candidate) async {
    final c = RTCIceCandidate(
      candidate['candidate'] as String?,
      candidate['sdpMid'] as String?,
      (candidate['sdpMLineIndex'] as num?)?.toInt(),
    );
    if (!_remoteSet) {
      _pendingRemote.add(c);
      return;
    }
    await _pc?.addCandidate(c);
  }

  @override
  void onLocalIce(void Function(Map<String, dynamic>) cb) => _onLocalIce = cb;

  @override
  void onStateChanged(void Function(VoicePeerState) cb) => _onState = cb;

  @override
  void setMuted(bool muted) {
    for (final track in _local?.getAudioTracks() ?? const []) {
      track.enabled = !muted;
    }
  }

  @override
  Future<void> setSpeaker(bool on) async {
    try {
      await Helper.setSpeakerphoneOn(on);
    } catch (error) {
      debugPrint('speakerphone: $error');
    }
  }

  @override
  Future<void> close() async {
    if (_ended) return;
    _ended = true;
    for (final track in _local?.getTracks() ?? const []) {
      await track.stop();
    }
    await _local?.dispose();
    await _remote?.dispose();
    _local = null;
    _remote = null;
    try {
      await _pc?.close();
    } catch (_) {}
    _pc = null;
  }
}
