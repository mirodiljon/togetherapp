import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The names are the ones the database uses, except for [other].
enum AppNotificationKind {
  message,
  diary,
  question,
  date,
  thinking,
  wish,
  other;

  static AppNotificationKind parse(Object? name) =>
      values.asNameMap()['$name'] ?? other;
}

@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.createdAt,
    required this.isRead,
  });

  factory AppNotification.fromRow(Map<String, dynamic> row) {
    return AppNotification(
      id: '${row['id']}',
      kind: AppNotificationKind.parse(row['kind']),
      createdAt:
          DateTime.tryParse('${row['created_at']}')?.toLocal() ??
          DateTime.now(),
      isRead: row['read_at'] != null,
    );
  }

  final String id;
  final AppNotificationKind kind;
  final DateTime createdAt;
  final bool isRead;

  AppNotification get read => isRead
      ? this
      : AppNotification(
          id: id,
          kind: kind,
          createdAt: createdAt,
          isRead: true,
        );
}

/// Several notifications of one kind from one day, shown as one line.
@immutable
class NotificationGroup {
  const NotificationGroup({
    required this.kind,
    required this.latest,
    required this.count,
    required this.unread,
  });

  final AppNotificationKind kind;
  final DateTime latest;
  final int count;
  final int unread;
}

/// Ten messages in a row should read "10 messages", not fill the screen.
/// Expects the newest first and keeps that order.
List<NotificationGroup> groupNotifications(List<AppNotification> items) {
  final groups = <NotificationGroup>[];
  final positions = <String, int>{};
  for (final item in items) {
    final day = item.createdAt;
    final key = '${item.kind.name}-${day.year}-${day.month}-${day.day}';
    final position = positions[key];
    if (position == null) {
      positions[key] = groups.length;
      groups.add(
        NotificationGroup(
          kind: item.kind,
          latest: item.createdAt,
          count: 1,
          unread: item.isRead ? 0 : 1,
        ),
      );
    } else {
      final group = groups[position];
      groups[position] = NotificationGroup(
        kind: group.kind,
        latest: group.latest,
        count: group.count + 1,
        unread: group.unread + (item.isRead ? 0 : 1),
      );
    }
  }
  return groups;
}

abstract interface class AppNotificationsApi {
  Future<List<AppNotification>> fetch(String userId);
  Future<void> markRead(String userId, AppNotificationKind? kind);
  Future<void> Function() watch(String userId, VoidCallback onNew);
}

/// The person's notifications inside the app: the bell, its number and the
/// numbers on the chat and diary tabs.
class AppNotificationsController extends ChangeNotifier {
  AppNotificationsController(this._api);

  final AppNotificationsApi _api;

  /// Called for each kind that has something new since the last load.
  ValueChanged<AppNotificationKind>? onNews;

  List<AppNotification> _all = const [];
  List<AppNotification> _items = const [];
  Set<AppNotificationKind> _hidden = const {};
  Object? _error;
  bool _loading = false;
  bool _loadedOnce = false;
  bool _disposed = false;
  String? _userId;
  Timer? _debounce;
  Future<void> Function()? _unwatch;

  /// The tab that is on screen. What arrives there counts as seen.
  AppNotificationKind? _visibleKind;

  List<AppNotification> get items => _items;
  Object? get error => _error;
  bool get isFirstLoad => _loading && !_loadedOnce;

  /// Leaves out the parts of the app that are switched off on this phone.
  void setHiddenKinds(Set<AppNotificationKind> kinds) {
    if (setEquals(kinds, _hidden)) return;
    _hidden = kinds;
    _setAll(_all);
    _notify();
  }

  void _setAll(List<AppNotification> all) {
    _all = all;
    _items = _hidden.isEmpty
        ? all
        : all.where((item) => !_hidden.contains(item.kind)).toList();
  }

  int get unreadCount => _items.where((item) => !item.isRead).length;

  int unreadOf(AppNotificationKind kind) =>
      _items.where((item) => !item.isRead && item.kind == kind).length;

  void start(String userId) {
    if (_userId == userId) return;
    _stopWatching();
    _userId = userId;
    _setAll(const []);
    _loadedOnce = false;
    _unwatch = _api.watch(userId, _scheduleReload);
    unawaited(reload());
  }

  void _scheduleReload() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), reload);
  }

  Future<void> reload() async {
    final userId = _userId;
    if (userId == null || _disposed) return;
    _loading = true;
    if (!_loadedOnce) _notify();
    try {
      final items = await _api.fetch(userId);
      if (_disposed || userId != _userId) return;
      final known = _all.map((item) => item.id).toSet();
      final news = !_loadedOnce
          ? const <AppNotificationKind>{}
          : {
              for (final item in items)
                if (!item.isRead && !known.contains(item.id)) item.kind,
            };
      _setAll(items);
      _error = null;
      _loadedOnce = true;
      news.difference(_hidden).forEach(onNews ?? (_) {});
      final visible = _visibleKind;
      if (visible != null && unreadOf(visible) > 0) {
        unawaited(markRead(visible));
      }
    } catch (error) {
      if (_disposed || userId != _userId) return;
      _error = error;
    } finally {
      _loading = false;
      _notify();
    }
  }

  void setVisibleKind(AppNotificationKind? kind) {
    _visibleKind = kind;
    if (kind != null && unreadOf(kind) > 0) unawaited(markRead(kind));
  }

  /// Marks one kind as read, or everything when [kind] is null.
  Future<void> markRead([AppNotificationKind? kind]) async {
    final userId = _userId;
    if (userId == null) return;
    final before = _all;
    _setAll([
      for (final item in _all)
        kind == null || item.kind == kind ? item.read : item,
    ]);
    _notify();
    try {
      await _api.markRead(userId, kind);
    } catch (error) {
      if (kDebugMode) debugPrint('Notifications: $error');
      if (_disposed || userId != _userId) return;
      // Not saved, so don't pretend it was.
      _setAll(before);
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _stopWatching() {
    _debounce?.cancel();
    final unwatch = _unwatch;
    _unwatch = null;
    if (unwatch != null) unawaited(unwatch().catchError((_) {}));
  }

  @override
  void dispose() {
    _disposed = true;
    _stopWatching();
    super.dispose();
  }
}

class SupabaseAppNotificationsApi implements AppNotificationsApi {
  const SupabaseAppNotificationsApi(this._client);

  final SupabaseClient _client;

  @override
  Future<List<AppNotification>> fetch(String userId) async {
    final rows = await _client
        .from('app_notifications')
        .select('id, kind, created_at, read_at')
        .eq('recipient_id', userId)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map(AppNotification.fromRow).toList();
  }

  @override
  Future<void> markRead(String userId, AppNotificationKind? kind) async {
    var query = _client
        .from('app_notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('recipient_id', userId)
        .isFilter('read_at', null);
    if (kind != null) query = query.eq('kind', kind.name);
    await query;
  }

  @override
  Future<void> Function() watch(String userId, VoidCallback onNew) {
    final channel = _client
        .channel('notifications-$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'app_notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_id',
            value: userId,
          ),
          callback: (_) => onNew(),
        )
        .subscribe();
    return () => _client.removeChannel(channel);
  }
}
