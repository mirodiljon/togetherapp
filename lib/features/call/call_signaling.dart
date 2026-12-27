import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// The kinds of message the two phones send each other to set up and tear down
/// an audio call. None of these is kept anywhere; they pass straight through
/// Supabase Realtime, so a call leaves no row in the database.
enum CallSignalType {
  /// "I'm calling you" — carries the first offer, so it also starts the ring.
  offer,

  /// "I picked up" — carries the answer.
  answer,

  /// A piece of the network path, sent as it is found, both ways.
  ice,

  /// "I hung up" or "I'm cancelling".
  hangUp,

  /// "No, thanks" from the person being called.
  decline,

  /// "I'm already on a call."
  busy,
}

/// One message from the partner's phone.
class CallSignal {
  const CallSignal({
    required this.type,
    required this.from,
    required this.callId,
    this.data,
  });

  final CallSignalType type;

  /// The user id of whoever sent it.
  final String from;

  /// Names the one call, so stray messages from an older call are ignored.
  final String callId;

  /// The offer or answer SDP, or an ICE candidate. Empty for hang-up and the
  /// like.
  final Map<String, dynamic>? data;

  static CallSignal? tryParse(Map<String, dynamic> payload) {
    final name = payload['type'];
    final from = payload['from'];
    final callId = payload['callId'];
    if (name is! String || from is! String || callId is! String) return null;
    final type = CallSignalType.values
        .where((t) => t.name == name)
        .firstOrNull;
    if (type == null) return null;
    final data = payload['data'];
    return CallSignal(
      type: type,
      from: from,
      callId: callId,
      data: data is Map<String, dynamic> ? data : null,
    );
  }
}

/// Carries the call messages between the two phones. The real one rides on a
/// Supabase Realtime channel; tests put a fake in its place.
abstract interface class CallSignaling {
  /// Begins listening. [onSignal] gets every message from the partner, never
  /// the phone's own.
  Future<void> start(void Function(CallSignal signal) onSignal);

  Future<void> send(
    CallSignalType type, {
    required String callId,
    Map<String, dynamic>? data,
  });

  Future<void> dispose();
}

/// Sends the call messages as Realtime broadcasts on a channel both phones of
/// the couple share. Broadcast, not a table, because an offer or a candidate
/// matters only in the moment and should leave nothing behind.
class SupabaseCallSignaling implements CallSignaling {
  SupabaseCallSignaling(
    this._client, {
    required this.coupleId,
    required this.userId,
  });

  final SupabaseClient _client;
  final String coupleId;
  final String userId;

  RealtimeChannel? _channel;
  bool _closed = false;

  @override
  Future<void> start(void Function(CallSignal signal) onSignal) async {
    if (_closed) return;
    final channel = _client.channel(
      'v3_call_$coupleId',
      opts: const RealtimeChannelConfig(ack: true),
    );
    channel.onBroadcast(
      event: 'signal',
      callback: (payload) {
        final signal = CallSignal.tryParse(Map<String, dynamic>.from(payload));
        // Ignore anything this phone sent, and anything malformed.
        if (signal == null || signal.from == userId) return;
        onSignal(signal);
      },
    );
    _channel = channel;
    final done = Completer<void>();
    channel.subscribe((status, _) {
      if (done.isCompleted) return;
      if (status == RealtimeSubscribeStatus.subscribed) {
        done.complete();
      } else if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        done.complete();
      }
    });
    await done.future;
  }

  @override
  Future<void> send(
    CallSignalType type, {
    required String callId,
    Map<String, dynamic>? data,
  }) async {
    final channel = _channel;
    if (channel == null || _closed) return;
    await channel.sendBroadcastMessage(
      event: 'signal',
      payload: {
        'type': type.name,
        'from': userId,
        'callId': callId,
        'data': ?data,
      },
    );
  }

  @override
  Future<void> dispose() async {
    _closed = true;
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      await _client.removeChannel(channel);
    }
  }
}
