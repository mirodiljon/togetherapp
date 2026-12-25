import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

@immutable
class PairRequest {
  const PairRequest({required this.id, required this.name});

  /// [list_pair_requests] sends `request_id` and `requester_name`.
  static PairRequest? fromRow(Object? row) {
    if (row is! Map) return null;
    final id = row['request_id'] ?? row['id'];
    if (id == null) return null;
    final name = '${row['requester_name'] ?? ''}'.trim();
    return PairRequest(id: '$id', name: name.isEmpty ? null : name);
  }

  final String id;
  final String? name;

  @override
  bool operator ==(Object other) =>
      other is PairRequest && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

enum SentRequestState { none, waiting, rejected }

abstract interface class PairingApi {
  Future<String> createCode();
  Future<void> sendRequest(String code);
  Future<List<PairRequest>> incoming();
  Future<SentRequestState> sent();
  Future<void> approve(String requestId);
  Future<void> reject(String requestId);
  Future<bool> isPaired();
}

/// `create_pair_invite` returns a table, which arrives as a list of rows.
String? parseInviteCode(Object? result) {
  final row = result is List ? result.firstOrNull : result;
  final code = row is Map ? row['code'] : row;
  final text = code?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

class SupabasePairingApi implements PairingApi {
  const SupabasePairingApi(this._client);

  final SupabaseClient _client;

  @override
  Future<String> createCode() async {
    final code = parseInviteCode(await _client.rpc('create_pair_invite'));
    if (code == null) throw StateError('No code in the answer');
    return code;
  }

  @override
  Future<void> sendRequest(String code) =>
      _client.rpc('request_pairing', params: {'p_code': code});

  @override
  Future<List<PairRequest>> incoming() async {
    final rows = await _client.rpc('list_pair_requests');
    if (rows is! List) return const [];
    return rows.map(PairRequest.fromRow).nonNulls.toList();
  }

  @override
  Future<SentRequestState> sent() async {
    final row = await _client
        .from('pair_requests')
        .select('status')
        .eq('sender_id', _client.auth.currentUser!.id)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return switch (row?['status']) {
      'pending' => SentRequestState.waiting,
      'rejected' => SentRequestState.rejected,
      _ => SentRequestState.none,
    };
  }

  @override
  Future<void> approve(String requestId) => _client.rpc(
    'approve_pair_request',
    params: {'p_request_id': requestId},
  );

  @override
  Future<void> reject(String requestId) =>
      _client.rpc('reject_pair_request', params: {'p_request_id': requestId});

  @override
  Future<bool> isPaired() async {
    final info = await _client.rpc('get_my_pairing_info');
    return info is Map && info['is_paired'] == true;
  }
}
