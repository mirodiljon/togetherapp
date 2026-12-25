import 'package:flutter/foundation.dart';
import 'package:together/features/notifications/app_notifications_controller.dart';

class FakeNotificationsApi implements AppNotificationsApi {
  List<AppNotification> rows = [];
  final List<AppNotificationKind?> marked = [];
  bool failFetch = false;
  bool failMark = false;
  int unwatches = 0;
  late VoidCallback onNew;

  void add(AppNotificationKind kind, {DateTime? at, bool read = false}) {
    rows.insert(
      0,
      AppNotification(
        id: '${rows.length}',
        kind: kind,
        createdAt: at ?? DateTime.now(),
        isRead: read,
      ),
    );
  }

  @override
  Future<List<AppNotification>> fetch(String userId) async {
    if (failFetch) throw StateError('no network');
    return List.of(rows);
  }

  @override
  Future<void> markRead(String userId, AppNotificationKind? kind) async {
    if (failMark) throw StateError('no network');
    marked.add(kind);
  }

  @override
  Future<void> Function() watch(String userId, VoidCallback onNew) {
    this.onNew = onNew;
    return () async => unwatches++;
  }
}
