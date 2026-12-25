import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/features.dart';
import '../dates/important_date.dart';
import '../daily_question/daily_question_controller.dart';
import '../notifications/app_notifications_controller.dart';
import '../wishes/wish.dart';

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
  DatesController? _dates;
  WishesController? _wishes;
  bool _thinking = false;

  /// Called when the dates have changed.
  VoidCallback? onDates;

  DailyQuestionController? get daily => _daily;
  DatesController? get dates => _dates;
  WishesController? get wishes => _wishes;

  /// Whether the "thinking of you" button is there.
  bool get canSendThinking => _thinking;

  Future<void> sendThinking() => _client.rpc<void>('send_thinking_of_you');

  /// Call it when the pair or a switch changes.
  void update({required String? coupleId, required String? userId}) {
    if (coupleId != _coupleId) {
      _close();
      _coupleId = coupleId;
    }
    bool wanted(AppFeature feature) =>
        coupleId != null && userId != null && _features.isActive(feature);

    _daily = _keep(
      _daily,
      wanted(AppFeature.dailyQuestion),
      () =>
          DailyQuestionController(SupabaseDailyQuestionApi(_client))..reload(),
    );
    _dates = _keep(
      _dates,
      wanted(AppFeature.importantDates),
      () =>
          DatesController(
              supabaseDates(_client, coupleId: coupleId!, userId: userId!),
            )
            ..addListener(() => onDates?.call())
            ..start(),
    );
    _wishes = _keep(
      _wishes,
      wanted(AppFeature.wishList),
      () => WishesController(
        supabaseWishes(_client, coupleId: coupleId!, userId: userId!),
      )..start(),
    );
    _thinking = wanted(AppFeature.thinkingOfYou);
  }

  /// After the app comes back, or when the person pulls the page down.
  Future<void> reload() async {
    await Future.wait([
      ?_daily?.reload(),
      ?_dates?.reload(),
      ?_wishes?.reload(),
    ]);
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
    _dates?.dispose();
    _dates = null;
    _wishes?.dispose();
    _wishes = null;
  }

  void dispose() => _close();
}
