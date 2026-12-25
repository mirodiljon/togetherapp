import '../notifications/app_notifications_controller.dart';

/// Decides when a "thinking of you" from the partner is shown.
///
/// One that came while the app was closed is shown when the app opens. Several
/// at once are one heart. A heart that was shown counts as read.
class HeartWatcher {
  HeartWatcher(
    this._notifications, {
    required this.canShow,
    required this.show,
  });

  final AppNotificationsController _notifications;

  /// Whether a person is looking at the app right now.
  final bool Function() canShow;
  final void Function() show;

  /// Kept in case marking it as read fails: it must not come up again.
  String? _lastShown;

  void check() {
    if (!canShow()) return;
    final waiting = _notifications.items.where(
      (item) => item.kind == AppNotificationKind.thinking && !item.isRead,
    );
    if (waiting.isEmpty || waiting.first.id == _lastShown) return;
    _lastShown = waiting.first.id;
    show();
    _notifications.markRead(AppNotificationKind.thinking);
  }
}
