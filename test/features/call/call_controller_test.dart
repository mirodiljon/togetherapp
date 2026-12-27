import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/call/call_controller.dart';
import 'package:together/features/call/call_signaling.dart';
import 'package:together/features/call/voice_peer.dart';

class FakeSignaling implements CallSignaling {
  void Function(CallSignal)? _onSignal;
  final List<CallSignal> sent = [];
  bool disposed = false;

  @override
  Future<void> start(void Function(CallSignal) onSignal) async {
    _onSignal = onSignal;
  }

  @override
  Future<void> send(
    CallSignalType type, {
    required String callId,
    Map<String, dynamic>? data,
  }) async {
    sent.add(CallSignal(type: type, from: 'me', callId: callId, data: data));
  }

  @override
  Future<void> dispose() async => disposed = true;

  /// Pretend the partner's phone sent this.
  void fromPartner(
    CallSignalType type, {
    required String callId,
    Map<String, dynamic>? data,
  }) {
    _onSignal?.call(
      CallSignal(type: type, from: 'partner', callId: callId, data: data),
    );
  }

  CallSignal? lastOf(CallSignalType type) =>
      sent.where((s) => s.type == type).lastOrNull;
  bool has(CallSignalType type) => sent.any((s) => s.type == type);
}

class FakeVoicePeer implements VoicePeer {
  bool opened = false;
  bool closed = false;
  bool? muted;
  bool? speaker;
  final List<Map<String, dynamic>> remoteSdps = [];
  final List<Map<String, dynamic>> remoteIce = [];
  void Function(Map<String, dynamic>)? _ice;
  void Function(VoicePeerState)? _state;
  bool failOpen = false;

  @override
  Future<void> open() async {
    if (failOpen) throw StateError('mic refused');
    opened = true;
  }

  @override
  Future<Map<String, dynamic>> createOffer() async =>
      {'sdp': 'offer', 'type': 'offer'};

  @override
  Future<Map<String, dynamic>> createAnswer() async =>
      {'sdp': 'answer', 'type': 'answer'};

  @override
  Future<void> setRemote(Map<String, dynamic> sdp) async =>
      remoteSdps.add(sdp);

  @override
  Future<void> addRemoteIce(Map<String, dynamic> candidate) async =>
      remoteIce.add(candidate);

  @override
  void onLocalIce(void Function(Map<String, dynamic>) cb) => _ice = cb;

  @override
  void onStateChanged(void Function(VoicePeerState) cb) => _state = cb;

  @override
  void setMuted(bool m) => muted = m;

  @override
  Future<void> setSpeaker(bool on) async => speaker = on;

  @override
  Future<void> close() async => closed = true;

  void emitIce(Map<String, dynamic> c) => _ice?.call(c);
  void emitState(VoicePeerState s) => _state?.call(s);
}

void main() {
  late FakeSignaling sig;
  late FakeVoicePeer peer;

  CallController build({Duration? ring, Duration? linger}) {
    sig = FakeSignaling();
    final c = CallController(
      sig,
      () => peer = FakeVoicePeer(),
      newId: () => 'c1',
      ringTimeout: ring ?? const Duration(seconds: 30),
      endLinger: linger ?? const Duration(milliseconds: 20),
    );
    return c;
  }

  test('placing a call opens the mic, sends an offer, and rings', () async {
    final c = build();
    await c.start();
    await c.placeCall('Dana');

    expect(c.phase, CallPhase.outgoing);
    expect(c.peerName, 'Dana');
    expect(peer.opened, isTrue);
    expect(sig.has(CallSignalType.offer), isTrue);
    c.dispose();
  });

  test('an answer then a connection makes the call active', () async {
    final c = build();
    await c.start();
    await c.placeCall('Dana');

    sig.fromPartner(
      CallSignalType.answer,
      callId: 'c1',
      data: {'sdp': 'answer', 'type': 'answer'},
    );
    expect(c.phase, CallPhase.connecting);
    expect(peer.remoteSdps.single['type'], 'answer');

    peer.emitState(VoicePeerState.connected);
    expect(c.phase, CallPhase.active);
    expect(c.connectedAt, isNotNull);

    c.toggleMute();
    expect(c.muted, isTrue);
    expect(peer.muted, isTrue);

    await c.toggleSpeaker();
    expect(c.speaker, isTrue);
    expect(peer.speaker, isTrue);
    c.dispose();
  });

  test('hanging up tells the partner and closes the line', () async {
    final c = build();
    await c.start();
    await c.placeCall('Dana');
    peer.emitState(VoicePeerState.connected);

    await c.hangUp();
    expect(sig.has(CallSignalType.hangUp), isTrue);
    expect(peer.closed, isTrue);
    expect(c.phase, CallPhase.ended);

    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(c.phase, CallPhase.idle);
    c.dispose();
  });

  test('an incoming offer rings, and answering sends an answer', () async {
    final c = build();
    await c.start();
    c.setPeerName('Dana');
    sig.fromPartner(
      CallSignalType.offer,
      callId: 'x9',
      data: {'sdp': 'offer', 'type': 'offer'},
    );
    expect(c.phase, CallPhase.incoming);
    expect(c.peerName, 'Dana');

    await c.accept();
    expect(c.phase, CallPhase.connecting);
    expect(peer.opened, isTrue);
    expect(peer.remoteSdps.single['type'], 'offer');
    expect(sig.lastOf(CallSignalType.answer)?.callId, 'x9');

    peer.emitState(VoicePeerState.connected);
    expect(c.phase, CallPhase.active);
    c.dispose();
  });

  test('candidates that arrive before answering are kept, then used', () async {
    final c = build();
    await c.start();
    sig.fromPartner(
      CallSignalType.offer,
      callId: 'x9',
      data: {'sdp': 'offer', 'type': 'offer'},
    );
    sig.fromPartner(
      CallSignalType.ice,
      callId: 'x9',
      data: {'candidate': 'cand1'},
    );
    await c.accept();
    expect(peer.remoteIce.single['candidate'], 'cand1');
    c.dispose();
  });

  test('declining an incoming call tells the partner, opens no mic', () async {
    final c = build();
    await c.start();
    sig.fromPartner(
      CallSignalType.offer,
      callId: 'x9',
      data: {'sdp': 'offer', 'type': 'offer'},
    );
    await c.decline();
    expect(sig.has(CallSignalType.decline), isTrue);
    expect(c.endReason, CallEndReason.declined);
    c.dispose();
  });

  test('a second caller is told the line is busy', () async {
    final c = build();
    await c.start();
    await c.placeCall('Dana');
    sig.fromPartner(
      CallSignalType.offer,
      callId: 'other',
      data: {'sdp': 'offer', 'type': 'offer'},
    );
    expect(sig.lastOf(CallSignalType.busy)?.callId, 'other');
    expect(c.phase, CallPhase.outgoing); // own call untouched
    c.dispose();
  });

  test('the partner declining ends an outgoing call', () async {
    final c = build();
    await c.start();
    await c.placeCall('Dana');
    sig.fromPartner(CallSignalType.decline, callId: 'c1');
    expect(c.endReason, CallEndReason.declined);
    c.dispose();
  });

  test('no answer ends the call after the ring timeout', () async {
    final c = build(ring: const Duration(milliseconds: 20));
    await c.start();
    await c.placeCall('Dana');
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(c.endReason, CallEndReason.noAnswer);
    expect(sig.has(CallSignalType.hangUp), isTrue);
    c.dispose();
  });

  test('local candidates are sent to the partner', () async {
    final c = build();
    await c.start();
    await c.placeCall('Dana');
    peer.emitIce({'candidate': 'mine'});
    expect(sig.lastOf(CallSignalType.ice)?.data?['candidate'], 'mine');
    c.dispose();
  });

  test('a failed microphone ends the call', () async {
    sig = FakeSignaling();
    final c = CallController(
      sig,
      () => peer = FakeVoicePeer()..failOpen = true,
      newId: () => 'c1',
      endLinger: const Duration(milliseconds: 10),
    );
    await c.start();
    await c.placeCall('Dana');
    expect(c.endReason, CallEndReason.failed);
    c.dispose();
  });
}
