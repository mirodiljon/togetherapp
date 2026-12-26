import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase_config.dart';
import 'location_problem.dart';
import 'sharing_loop.dart';

/// What lets a running sharing speak for this person while the app is closed.
///
/// It is the sharing's own key: the server takes a place or a "stop" for it and
/// nothing else, and it dies with the sharing. A server from before those keys
/// gets the sign-in of one hour instead. The background part never renews the
/// session itself, because two parts of the app doing that would sign the
/// person out.
@immutable
class SharingPass {
  const SharingPass.key(
    this.value, {
    required this.userId,
    required this.languageCode,
    this.until,
    this.isStopping = false,
  }) : isKey = true;

  const SharingPass.signIn(
    this.value, {
    required this.userId,
    required this.languageCode,
    required DateTime this.until,
  }) : isKey = false,
       isStopping = false;

  final String value;
  final bool isKey;
  final String userId;

  /// The words on the notification, also after the phone was restarted.
  final String languageCode;

  /// Null: until the person stops it.
  final DateTime? until;

  /// The person has stopped it, but the server doesn't know yet.
  final bool isStopping;

  bool isOver(DateTime now) => until != null && !until!.isAfter(now);

  SharingPass get stopping => SharingPass.key(
    value,
    userId: userId,
    languageCode: languageCode,
    until: until,
    isStopping: true,
  );

  String toJson() => jsonEncode({
    'value': value,
    'key': isKey,
    'user': userId,
    'language': languageCode,
    'until': until?.millisecondsSinceEpoch,
    'stopping': isStopping,
  });

  static SharingPass? tryParse(Object? json) {
    if (json is! String) return null;
    try {
      final data = jsonDecode(json) as Map<String, dynamic>;
      final until = switch (data['until']) {
        final int at => DateTime.fromMillisecondsSinceEpoch(at),
        _ => null,
      };
      final value = data['value'] as String;
      final userId = data['user'] as String;
      final languageCode = data['language'] as String;
      return data['key'] == true
          ? SharingPass.key(
              value,
              userId: userId,
              languageCode: languageCode,
              until: until,
              isStopping: data['stopping'] == true,
            )
          : SharingPass.signIn(
              value,
              userId: userId,
              languageCode: languageCode,
              until: until!,
            );
    } catch (_) {
      return null;
    }
  }

  static const _storageKey = 'location_sharing_pass';

  /// The app and its background part read the same place.
  static Future<SharingPass?> load() async =>
      tryParse(await FlutterForegroundTask.getData<String>(key: _storageKey));

  Future<void> save() =>
      FlutterForegroundTask.saveData(key: _storageKey, value: toJson());

  static Future<void> forget() =>
      FlutterForegroundTask.removeData(key: _storageKey);

  /// A connection that knows nothing but this pass.
  SupabaseClient connect() => SupabaseClient(
    supabaseUrl,
    supabaseKey,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    accessToken: isKey ? null : () async => value,
  );

  Future<void> send(
    SupabaseClient client,
    Fix fix, {
    bool isResting = false,
    int? battery,
    bool charging = false,
  }) async {
    final place = {'p_latitude': fix.latitude, 'p_longitude': fix.longitude};
    if (!isKey) {
      await client.rpc<void>('update_my_location', params: place);
      return;
    }
    final params = <String, dynamic>{
      'p_key': value,
      ...place,
      'p_resting': isResting,
    };
    if (battery != null) {
      params['p_battery'] = battery;
      params['p_charging'] = charging;
    }
    final isStored = await client.rpc<bool>(
      'share_location_with_key',
      params: params,
    );
    if (!isStored) throw const LocationException(LocationProblem.notAllowed);
  }

  /// Takes this person off the map.
  Future<void> end(SupabaseClient client) => isKey
      ? client.rpc<bool>(
          'stop_location_sharing_with_key',
          params: {'p_key': value},
        )
      : client.rpc<void>('stop_my_location_sharing');
}
