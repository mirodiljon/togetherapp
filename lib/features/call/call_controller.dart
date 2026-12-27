import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'call_signaling.dart';
import 'voice_peer.dart';

/// Where a call stands, from the person's side.
enum CallPhase {
  /// No call.
  idle,

  /// This phone is calling and waiting for the other to pick up.
  outgoing,

  /// The partner is calling; the phone is ringing.
  incoming,

  /// Both sides said yes; the voice link is being set up.
  connecting,

  /// Talking.
  active,

  /// Just ended; the screen shows why for a moment, then clears.
  ended,
}

/// Why a call ended, so the screen can say a word about it.
enum CallEndReason { hungUp, declined, busy, failed, noAnswer, cancelled }

/// Runs one audio call at a time: places and answers calls, keeps the voice
/// link and the ringing in step, and tells the screen what to show.
///
/// It needs no database. The two phones talk over [CallSignaling], and the
/// sound travels straight between them.
class CallController extends ChangeNotifier {
  CallController(
    this._signaling,
    this._makePeer, {
    String Function()? newId,
    DateTime Function()? now,
    this.ringTimeout = const Duration(seconds: 45),
    this.endLinger = const Duration(milliseconds: 1600),
  }) : _newId = newId ?? _randomId,
       _now = now ?? DateTime.now;

  final CallSignaling _signaling;
  final VoicePeerFactory _makePeer;
  final String Function() _newId;
  final DateTime Function() _now;

  /// How long the other phone rings before the call gives up.
  final Duration ringTimeout;

  /// How long the ended screen lingers before it clears.
  final Duration endLinger;

  CallPhase _phase = CallPhase.idle;
  CallPhase get phase => _phase;

  String? _peerName;

  /// The partner's name, for the screen.
  String? get peerName => _peerName;

  bool _muted = false;
  bool get muted => _muted;

  bool _speaker = false;
  bool get speaker => _speaker;

  DateTime? _connectedAt;

  /// When the two sides connected, so the screen can count the minutes.
  DateTime? get connectedAt => _connectedAt;

  CallEndReason? _endReason;
  CallEndReason? get endReason => _endReason;

  bool get isBusy => _phase != CallPhase.idle && _phase != CallPhase.ended;

  String? _callId;
  VoicePeer? _peer;
  Map<String, dynamic>? _pendingOffer;
  final List<Map<String, dynamic>> _pendingIce = [];
  Timer? _ringTimer;
  Timer? _lingerTimer;
  bool _started = false;
  bool _disposed = false;

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    await _signaling.start(_onSignal);
  }

  /// The person taps "call". [name] is just for the screen.
  Future<void> placeCall(String name) async {
    if (isBusy) return;
    _reset();
    _callId = _newId();
    _peerName = name;
    _phase = CallPhase.outgoing;
    notifyListeners();
    try {
      final peer = _makePeer();
      _peer = peer;
      _wirePeer(peer);
      await peer.open();
      final offer = await peer.createOffer();
      await _signaling.send(
        CallSignalType.offer,
        callId: _callId!,
        data: offer,
      );
      _armRingTimer();
    } catch (error) {
      debugPrint('placeCall: $error');
      await _finish(CallEndReason.failed);
    }
  }

  /// The person taps "answer".
  Future<void> accept() async {
    if (_phase != CallPhase.incoming) return;
    final offer = _pendingOffer;
    final callId = _callId;
    if (offer == null || callId == null) return;
    _ringTimer?.cancel();
    _phase = CallPhase.connecting;
    notifyListeners();
    try {
      final peer = _makePeer();
      _peer = peer;
      _wirePeer(peer);
      await peer.open();
      await peer.setRemote(offer);
      for (final c in _pendingIce) {
        await peer.addRemoteIce(c);
      }
      _pendingIce.clear();
      final answer = await peer.createAnswer();
      await _signaling.send(CallSignalType.answer, callId: callId, data: answer);
    } catch (error) {
      debugPrint('accept: $error');
      await _finish(CallEndReason.failed);
    }
  }

  /// The person taps "decline" on an incoming call.
  Future<void> decline() async {
    if (_phase != CallPhase.incoming) return;
    final callId = _callId;
    if (callId != null) {
      await _signaling.send(CallSignalType.decline, callId: callId);
    }
    await _finish(CallEndReason.declined, notifyPeer: false);
  }

  /// The person taps "end", or cancels an outgoing call.
  Future<void> hangUp() async {
    if (!isBusy) return;
    final callId = _callId;
    if (callId != null) {
      await _signaling.send(CallSignalType.hangUp, callId: callId);
    }
    await _finish(
      _phase == CallPhase.outgoing
          ? CallEndReason.cancelled
          : CallEndReason.hungUp,
      notifyPeer: false,
    );
  }

  void toggleMute() {
    _muted = !_muted;
    _peer?.setMuted(_muted);
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    _speaker = !_speaker;
    notifyListeners();
    await _peer?.setSpeaker(_speaker);
  }

  void _onSignal(CallSignal signal) {
    switch (signal.type) {
      case CallSignalType.offer:
        _onIncomingOffer(signal);
      case CallSignalType.answer:
        _onAnswer(signal);
      case CallSignalType.ice:
        _onRemoteIce(signal);
      case CallSignalType.hangUp:
        if (signal.callId == _callId && isBusy) {
          unawaited(
            _finish(
              _phase == CallPhase.incoming
                  ? CallEndReason.cancelled
                  : CallEndReason.hungUp,
              notifyPeer: false,
            ),
          );
        }
      case CallSignalType.decline:
        if (signal.callId == _callId && _phase == CallPhase.outgoing) {
          unawaited(_finish(CallEndReason.declined, notifyPeer: false));
        }
      case CallSignalType.busy:
        if (signal.callId == _callId && _phase == CallPhase.outgoing) {
          unawaited(_finish(CallEndReason.busy, notifyPeer: false));
        }
    }
  }

  void _onIncomingOffer(CallSignal signal) {
    if (isBusy) {
      // Already on a call (or calling): let them know, drop this one.
      if (signal.callId != _callId) {
        unawaited(
          _signaling.send(CallSignalType.busy, callId: signal.callId),
        );
      }
      return;
    }
    _reset();
    _callId = signal.callId;
    _pendingOffer = signal.data;
    _peerName = _peerName; // kept from setPair via [arrivingFrom]
    _phase = CallPhase.incoming;
    notifyListeners();
    _armRingTimer();
  }

  void _onAnswer(CallSignal signal) {
    if (signal.callId != _callId) return;
    if (_phase != CallPhase.outgoing) return;
    _ringTimer?.cancel();
    _phase = CallPhase.connecting;
    notifyListeners();
    final data = signal.data;
    if (data != null) unawaited(_peer?.setRemote(data));
  }

  void _onRemoteIce(CallSignal signal) {
    if (signal.callId != _callId) return;
    final data = signal.data;
    if (data == null) return;
    final peer = _peer;
    if (peer == null) {
      // An incoming call whose candidates arrive before we pick up.
      _pendingIce.add(data);
      return;
    }
    unawaited(peer.addRemoteIce(data));
  }

  void _wirePeer(VoicePeer peer) {
    peer.onLocalIce((candidate) {
      final callId = _callId;
      if (callId != null) {
        unawaited(
          _signaling.send(CallSignalType.ice, callId: callId, data: candidate),
        );
      }
    });
    peer.onStateChanged((state) {
      switch (state) {
        case VoicePeerState.connected:
          if (_phase == CallPhase.connecting ||
              _phase == CallPhase.outgoing) {
            _ringTimer?.cancel();
            _connectedAt = _now();
            _phase = CallPhase.active;
            notifyListeners();
          }
        case VoicePeerState.failed:
          if (isBusy) unawaited(_finish(CallEndReason.failed));
        case VoicePeerState.closed:
          if (_phase == CallPhase.active) {
            unawaited(_finish(CallEndReason.hungUp, notifyPeer: false));
          }
        case VoicePeerState.connecting:
          break;
      }
    });
  }

  /// The partner's name for an incoming call, set by the shell when the pair
  /// is known.
  void setPeerName(String? name) {
    if (name == _peerName) return;
    _peerName = name;
    if (_phase == CallPhase.incoming) notifyListeners();
  }

  void _armRingTimer() {
    _ringTimer?.cancel();
    _ringTimer = Timer(ringTimeout, () {
      if (_phase == CallPhase.outgoing) {
        final callId = _callId;
        if (callId != null) {
          unawaited(_signaling.send(CallSignalType.hangUp, callId: callId));
        }
        unawaited(_finish(CallEndReason.noAnswer, notifyPeer: false));
      } else if (_phase == CallPhase.incoming) {
        unawaited(_finish(CallEndReason.noAnswer, notifyPeer: false));
      }
    });
  }

  Future<void> _finish(
    CallEndReason reason, {
    bool notifyPeer = true,
  }) async {
    _ringTimer?.cancel();
    final callId = _callId;
    final peer = _peer;
    _peer = null;
    // Show the ended state at once, then tidy up the line behind it.
    _endReason = reason;
    _phase = CallPhase.ended;
    _connectedAt = null;
    _pendingOffer = null;
    _pendingIce.clear();
    _muted = false;
    _speaker = false;
    notifyListeners();
    if (notifyPeer && callId != null) {
      await _signaling.send(CallSignalType.hangUp, callId: callId);
    }
    await peer?.close();
    if (_disposed) return;
    _lingerTimer?.cancel();
    _lingerTimer = Timer(endLinger, () {
      if (_phase == CallPhase.ended) {
        _phase = CallPhase.idle;
        _callId = null;
        notifyListeners();
      }
    });
  }

  void _reset() {
    _ringTimer?.cancel();
    _lingerTimer?.cancel();
    _pendingOffer = null;
    _pendingIce.clear();
    _connectedAt = null;
    _endReason = null;
    _muted = false;
    _speaker = false;
  }

  static String _randomId() {
    final r = Random();
    return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  @override
  void dispose() {
    _disposed = true;
    _ringTimer?.cancel();
    _lingerTimer?.cancel();
    unawaited(_peer?.close());
    unawaited(_signaling.dispose());
    super.dispose();
  }
}
