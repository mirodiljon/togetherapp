import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../../core/features.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/widgets/glass_card.dart';

/// Switches the notifications of a closed app. Switching them on asks Android's
/// own permission first, and leaves them off when the person says no there.
Future<void> switchClosedNotifications(
  BuildContext context,
  FeaturesController features, {
  required bool on,
}) async {
  if (on && !await _askToNotify()) {
    await features.setOn(AppFeature.closedNotifications, false);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          tr(
            context,
            uz:
                'Bildirishnomaga ruxsat berilmagan. Uni telefon '
                'sozlamalarida, Together ilovasida yoqing.',
            en:
                'Notifications are not allowed. Allow them for Together in '
                'the phone’s settings.',
          ),
        ),
      ),
    );
    return;
  }
  await features.setOn(AppFeature.closedNotifications, on);
}

Future<bool> _askToNotify() async {
  if (kIsWeb) return false;
  try {
    final now = await FlutterForegroundTask.checkNotificationPermission();
    if (now == NotificationPermission.granted) return true;
    final then = await FlutterForegroundTask.requestNotificationPermission();
    return then == NotificationPermission.granted;
  } on MissingPluginException {
    return false;
  } on PlatformException catch (error) {
    debugPrint('Notification permission: ${error.code}');
    return false;
  }
}

/// Asks once, on the first tab, whether news may come while the app is closed.
/// Either answer makes it go away for good. The switch stays in Settings.
class ClosedNewsCard extends StatelessWidget {
  const ClosedNewsCard({super.key, required this.features});

  final FeaturesController features;

  static bool isNeeded(FeaturesController features) =>
      features.isAvailable(AppFeature.closedNotifications) &&
      !features.isChosen(AppFeature.closedNotifications);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    color: TogetherColors.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(
                            context,
                            uz: 'Ilova yopiq paytda ham xabar kelsinmi?',
                            en: 'Be told while the app is closed too?',
                          ),
                          style: text.titleSmall,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr(
                            context,
                            uz:
                                'Yangi xabar va muhim sanalar haqida '
                                'bildirishnoma keladi. Xabar matni unda '
                                'ko‘rinmaydi.',
                            en:
                                'You get a notification about new messages '
                                'and dates. It never shows what a message '
                                'says.',
                          ),
                          style: text.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                children: [
                  TextButton(
                    onPressed: () =>
                        switchClosedNotifications(context, features, on: false),
                    child: Text(tr(context, uz: 'Kerak emas', en: 'No')),
                  ),
                  TextButton(
                    onPressed: () =>
                        switchClosedNotifications(context, features, on: true),
                    child: Text(tr(context, uz: 'Ha, yoqing', en: 'Yes')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
