import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/photo_picker.dart';
import '../pairing/ended_pair.dart' as ending;
import '../pairing/ended_pair.dart' show EndedPair;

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

  /// The ended pair this person has not left yet.
  Future<EndedPair?> loadEndedPair();
  Future<void> leaveEndedPair();
  Future<String> signAvatar(String path);
  Future<void> saveProfile(Map<String, dynamic> changes);

  /// Stores a new profile photo and returns its path.
  Future<String> uploadAvatar(NewPhoto photo);

  /// Deletes this person's own profile photos that are not in [keep].
  Future<void> removeOldAvatars(Set<String> keep);
}

/// Where a new profile photo goes: `<user>/avatar_<digits>.<ext>`, the only
/// shape the storage rules accept.
({String path, String contentType}) avatarUploadTarget(
  String userId,
  String fileName,
  DateTime now,
) {
  final dot = fileName.lastIndexOf('.');
  final raw = dot == -1 ? '' : fileName.substring(dot + 1).toLowerCase();
  final (ext, type) = switch (raw) {
    'png' => ('png', 'image/png'),
    'webp' => ('webp', 'image/webp'),
    _ => ('jpg', 'image/jpeg'),
  };
  return (
    path: '$userId/avatar_${now.millisecondsSinceEpoch}.$ext',
    contentType: type,
  );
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
  EndedPair? _endedPair;
  String? _avatarUrl;
  ({NewPhoto photo, String path})? _sentPhoto;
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

  /// Set while an ended pair still keeps this person from a new one.
  EndedPair? get endedPair => _endedPair;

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
      final ended = pair == null ? await _loadEndedPair() : null;
      final (mine, theirs) = await (
        _photo(profile['avatar_path']),
        _photo(pair?.partnerProfile['avatar_path']),
      ).wait;
      if (_disposed || request != _request) return true;
      _profile = profile;
      _pair = pair;
      _endedPair = ended;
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

  /// Finishes once the changes are stored, and throws when they are not.
  Future<void> saveProfile(
    Map<String, dynamic> changes, {
    NewPhoto? photo,
  }) async {
    String? path;
    if (photo != null) {
      // Trying again after a failure does not send the photo a second time.
      final sent = _sentPhoto;
      path = sent != null && identical(sent.photo, photo)
          ? sent.path
          : await _api.uploadAvatar(photo);
      _sentPhoto = (photo: photo, path: path);
    }
    final all = {...changes, 'avatar_path': ?path};
    await _api.saveProfile(all);
    _sentPhoto = null;
    final before = _text(_profile?['avatar_path']);
    // Stored is stored, even when the refresh below finds no connection.
    _profile = {...?_profile, ...all};
    await refresh();
    if (path == null) return;
    try {
      // The partner's phone may still show the photo before this one.
      await _api.removeOldAvatars({path, ?before});
    } catch (error) {
      if (kDebugMode) debugPrint('Old avatars: $error');
    }
  }

  /// Throws when it did not work, and can then be tried again.
  Future<void> leaveEndedPair() async {
    await _api.leaveEndedPair();
    // Done is done, even when the refresh below finds no connection.
    _endedPair = null;
    await refresh();
  }

  /// Only the way to a new pair needs it, so it must not stop the app.
  Future<EndedPair?> _loadEndedPair() async {
    try {
      return await _api.loadEndedPair();
    } catch (error) {
      if (kDebugMode) debugPrint('Ended pair: $error');
      return _endedPair;
    }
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
  Future<EndedPair?> loadEndedPair() => ending.loadEndedPair(_client);

  @override
  Future<void> leaveEndedPair() => ending.leaveEndedPair(_client);

  @override
  Future<String> signAvatar(String path) =>
      _client.storage.from('avatars').createSignedUrl(path, 3600);

  @override
  Future<void> saveProfile(Map<String, dynamic> changes) async {
    // The database skips rows it does not allow without an error.
    final saved = await _client
        .from('profiles')
        .update({
          ...changes,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', _client.auth.currentUser!.id)
        .select('id');
    if (saved.isEmpty) throw StateError('The profile was not saved.');
  }

  @override
  Future<String> uploadAvatar(NewPhoto photo) async {
    final target = avatarUploadTarget(
      _client.auth.currentUser!.id,
      photo.name,
      DateTime.now(),
    );
    await _client.storage
        .from('avatars')
        .uploadBinary(
          target.path,
          photo.bytes,
          fileOptions: FileOptions(contentType: target.contentType),
        );
    return target.path;
  }

  @override
  Future<void> removeOldAvatars(Set<String> keep) async {
    final folder = _client.auth.currentUser!.id;
    final bucket = _client.storage.from('avatars');
    final old = [
      for (final file in await bucket.list(path: folder))
        if (!keep.contains('$folder/${file.name}')) '$folder/${file.name}',
    ];
    if (old.isNotEmpty) await bucket.remove(old);
  }
}
