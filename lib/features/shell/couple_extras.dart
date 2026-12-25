import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/features.dart';
import '../daily_question/daily_question_controller.dart';
import '../notifications/app_notifications_controller.dart';

/// The optional parts of one pair.
///
/// A part exists only while it is switched on. Switching it off closes its
/// connections as well, not just its card on the first tab.
class CoupleExtras {
  CoupleExtras(this._client, this._features);

  final SupabaseClient _client;
  final FeaturesController _features;

  String? _coupleId;
  DailyQuestionController? _daily;

  DailyQuestionController? get daily => _daily;

  /// Call it when the pair or a switch changes.
  void update({required String? coupleId}) {
    if (coupleId != _coupleId) {
      _close();
      _coupleId = coupleId;
    }
    bool wanted(AppFeature feature) =>
        coupleId != null && _features.isActive(feature);

    _daily = _keep(
      _daily,
      wanted(AppFeature.dailyQuestion),
      () => DailyQuestionController(SupabaseDailyQuestionApi(_client))..reload(),
    );
  }

  /// After the app comes back, or when the person pulls the page down.
  Future<void> reload() async {
    await Future.wait([?_daily?.reload()]);
  }

  /// Something new arrived from the partner.
  void onNews(AppNotificationKind kind) {
    switch (kind) {
      case AppNotificationKind.question:
        _daily?.reload();
      default:
        break;
    }
  }

  static T? _keep<T extends ChangeNotifier>(
    T? current,
    bool wanted,
    T Function() create,
  ) {
    if (wanted) return current ?? create();
    current?.dispose();
    return null;
  }

  void _close() {
    _daily?.dispose();
    _daily = null;
  }

  void dispose() => _close();
}
