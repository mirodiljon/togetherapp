import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The pair as the server knows it.
@immutable
class PairInfo {
  const PairInfo({
    required this.coupleId,
    required this.partnerProfile,
    this.pairedSince,
  });

  final String coupleId;
  final Map<String, dynamic> partnerProfile;
  final DateTime? pairedSince;

  String get partnerId => '${partnerProfile['id']}';
}

abstract interface class SessionApi {
  String? get userId;
  String? get email;
  Future<Map<String, dynamic>> loadMyProfile();
  Future<PairInfo?> loadPair();
  Future<String> signAvatar(String path);
  Future<void> saveProfile(Map<String, dynamic> changes);
}

/// Who is signed in, who their partner is, and the two photos.
///
/// Every tab and every page opened on top of the tabs reads from here, so a
/// new name or a new pair shows up everywhere at once.
class SessionController extends ChangeNotifier {
  SessionController(this._api, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// Links live for an hour. Reusing one keeps the photo in the image cache.
  static const _linkLifetime = Duration(minutes: 50);

  final SessionApi _api;
  final DateTime Function() _now;
  final Map<String, ({String url, DateTime signedAt})> _links = {};

  Map<String, dynamic>? _profile;
  PairInfo? _pair;
  String? _avatarUrl;
  String? _partnerAvatarUrl;
  Object? _error;
  bool _loading = true;
  bool _disposed = false;
  int _request = 0;

  Map<String, dynamic>? get profile => _profile;
  Map<String, dynamic>? get partnerProfile => _pair?.partnerProfile;
  String? get userId => _api.userId;
  String? get email => _api.email;
  String? get coupleId => _pair?.coupleId;
  String? get partnerId => _pair?.partnerId;
  DateTime? get pairedSince => _pair?.pairedSince;
  String? get avatarUrl => _avatarUrl;
  String? get partnerAvatarUrl => _partnerAvatarUrl;
  bool get isPaired => _pair != null;

  /// Only set while there is nothing to show. A failed refresh keeps the old
  /// content on screen.
  Object? get error => _profile == null ? _error : null;
  bool get isLoading => _loading && _profile == null;

  String? get userName => _text(_profile?['display_name']);
  String? get partnerName => _text(partnerProfile?['display_name']);

  /// The first day counts as day one.
  int get togetherDays {
    final since = pairedSince;
    if (since == null) return 0;
    final today = _now();
    final from = DateTime.utc(since.year, since.month, since.day);
    final to = DateTime.utc(today.year, today.month, today.day);
    final days = to.difference(from).inDays + 1;
    return days < 1 ? 1 : days;
  }

  /// Returns false when nothing new could be loaded.
  Future<bool> refresh() async {
    final request = ++_request;
    _loading = true;
    if (_profile == null) _notify();
    try {
      final (profile, pair) = await (
        _api.loadMyProfile(),
        _api.loadPair(),
      ).wait;
      final (mine, theirs) = await (
        _photo(profile['avatar_path']),
        _photo(pair?.partnerProfile['avatar_path']),
      ).wait;
      if (_disposed || request != _request) return true;
      _profile = profile;
      _pair = pair;
      _avatarUrl = mine;
      _partnerAvatarUrl = theirs;
      _error = null;
      return true;
    } on ParallelWaitError<dynamic, dynamic> catch (error) {
      if (_disposed || request != _request) return false;
      _error = _firstError(error);
      return false;
    } catch (error) {
      if (_disposed || request != _request) return false;
      _error = error;
      return false;
    } finally {
      if (request == _request) {
        _loading = false;
        _notify();
      }
    }
  }

  Future<void> saveProfile(Map<String, dynamic> changes) async {
    await _api.saveProfile(changes);
    await refresh();
  }

  /// A missing photo must never keep the app from opening.
  Future<String?> _photo(Object? value) async {
    final path = _text(value);
    if (path == null) return null;
    final known = _links[path];
    if (known != null && _now().difference(known.signedAt) < _linkLifetime) {
      return known.url;
    }
    try {
      final url = await _api.signAvatar(path);
      _links[path] = (url: url, signedAt: _now());
      return url;
    } catch (error) {
      if (kDebugMode) debugPrint('Avatar: $error');
      return known?.url;
    }
  }

  static Object _firstError(ParallelWaitError<dynamic, dynamic> error) {
    final errors = error.errors;
    if (errors is (AsyncError?, AsyncError?)) {
      return (errors.$1 ?? errors.$2)?.error ?? error;
    }
    return error;
  }

  static String? _text(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class SupabaseSessionApi implements SessionApi {
  const SupabaseSessionApi(this._client);

  final SupabaseClient _client;

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  String? get email => _client.auth.currentUser?.email;

  @override
  Future<Map<String, dynamic>> loadMyProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) throw const AuthException('Session is missing');
    final row = await _client
        .from('profiles')
        .select()
        .eq('id', user.id)
        .maybeSingle();
    if (row != null) return row;

    // Normally a trigger creates the row at sign-up.
    await _client.from('profiles').upsert({
      'id': user.id,
      'display_name': user.userMetadata?['display_name'] ?? '',
      'bio': '',
    });
    return _client.from('profiles').select().eq('id', user.id).single();
  }

  @override
  Future<PairInfo?> loadPair() async {
    final info = await _client.rpc('get_my_pairing_info');
    if (info is! Map || info['is_paired'] != true) return null;
    final partner = info['partner_profile'];
    final coupleId = info['couple_id'];
    if (partner is! Map || coupleId == null) return null;

    DateTime? since;
    try {
      final couple = await _client
          .from('couples')
          .select('created_at')
          .eq('id', '$coupleId')
          .maybeSingle();
      since = DateTime.tryParse('${couple?['created_at']}')?.toLocal();
    } catch (error) {
      // Only the day counter needs it.
      if (kDebugMode) debugPrint('Pair date: $error');
    }
    return PairInfo(
      coupleId: '$coupleId',
      partnerProfile: Map<String, dynamic>.from(partner),
      pairedSince: since,
    );
  }

  @override
  Future<String> signAvatar(String path) =>
      _client.storage.from('avatars').createSignedUrl(path, 3600);

  @override
  Future<void> saveProfile(Map<String, dynamic> changes) {
    return _client
        .from('profiles')
        .update({
          ...changes,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', _client.auth.currentUser!.id);
  }
}
