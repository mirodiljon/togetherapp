import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:together/features/call/call_controller.dart';
import 'package:together/features/call/call_screen.dart';
import 'package:together/features/call/call_signaling.dart';
import 'package:together/features/call/voice_peer.dart';

class _Sig implements CallSignaling {
  void Function(CallSignal)? _cb;
  @override
  Future<void> start(void Function(CallSignal) onSignal) async => _cb = onSignal;
  @override
  Future<void> send(
    CallSignalType type, {
    required String callId,
    Map<String, dynamic>? data,
  }) async {}
  @override
  Future<void> dispose() async {}
  void offer() => _cb?.call(
    const CallSignal(
      type: CallSignalType.offer,
      from: 'partner',
      callId: 'c1',
      data: {'sdp': 'o', 'type': 'offer'},
    ),
  );
}

class _Peer implements VoicePeer {
  void Function(VoicePeerState)? _state;
  @override
  Future<void> open() async {}
  @override
  Future<Map<String, dynamic>> createOffer() async => {'sdp': 'o', 'type': 'offer'};
  @override
  Future<Map<String, dynamic>> createAnswer() async =>
      {'sdp': 'a', 'type': 'answer'};
  @override
  Future<void> setRemote(Map<String, dynamic> sdp) async {}
  @override
  Future<void> addRemoteIce(Map<String, dynamic> c) async {}
  @override
  void onLocalIce(void Function(Map<String, dynamic>) cb) {}
  @override
  void onStateChanged(void Function(VoicePeerState) cb) => _state = cb;
  @override
  void setMuted(bool m) {}
  @override
  Future<void> setSpeaker(bool on) async {}
  @override
  Future<void> close() async {}
  void connect() => _state?.call(VoicePeerState.connected);
}

void main() {
  Widget host(CallController c) => MaterialApp(
    home: CallScreen(controller: c, partnerAvatarUrl: ''),
  );

  testWidgets('an incoming call shows answer and decline', (tester) async {
    final sig = _Sig();
    final c = CallController(sig, _Peer.new, newId: () => 'c1');
    await c.start();
    c.setPeerName('Dana');
    sig.offer();
    await tester.pumpWidget(host(c));
    await tester.pump();

    expect(find.text('Dana'), findsOneWidget);
    expect(find.byIcon(Icons.call_rounded), findsOneWidget); // answer
    expect(find.byIcon(Icons.call_end_rounded), findsOneWidget); // decline
    c.dispose();
  });

  testWidgets('an active call shows mute, end and speaker', (tester) async {
    final peer = _Peer();
    final sig = _Sig();
    final c = CallController(sig, () => peer, newId: () => 'c1');
    await c.start();
    await c.placeCall('Dana');
    peer.connect();
    await tester.pumpWidget(host(c));
    await tester.pump();

    expect(find.byIcon(Icons.mic_rounded), findsOneWidget); // not muted
    expect(find.byIcon(Icons.call_end_rounded), findsOneWidget); // end
    expect(find.byIcon(Icons.volume_down_rounded), findsOneWidget); // speaker
    c.dispose();
  });
}
