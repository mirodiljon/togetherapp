import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/glass_card.dart';
import 'app_notifications_controller.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({
    super.key,
    required this.controller,
    required this.partnerName,
    required this.onOpen,
  });

  final AppNotificationsController controller;
  final String? partnerName;

  /// Opens the place a notification is about.
  final ValueChanged<AppNotificationKind> onOpen;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final groups = groupNotifications(controller.items);
        return Scaffold(
          appBar: AppBar(
            title: Text(
              tr(context, uz: 'Bildirishnomalar', en: 'Notifications'),
            ),
            actions: [
              if (controller.unreadCount > 0)
                IconButton(
                  tooltip: tr(
                    context,
                    uz: 'Hammasini o‘qilgan qilish',
                    en: 'Mark all as read',
                  ),
                  onPressed: controller.markRead,
                  icon: const Icon(Icons.done_all_rounded),
                ),
            ],
          ),
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: controller.reload,
              child: _body(context, groups),
            ),
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, List<NotificationGroup> groups) {
    if (controller.isFirstLoad) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = controller.error;
    if (groups.isEmpty) {
      // A list, so that pulling down works here too.
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 80, 20, 20),
        children: [
          EmptyStateWidget(
            icon: Icon(
              error == null
                  ? Icons.notifications_none_rounded
                  : Icons.cloud_off_rounded,
              size: 48,
              color: TogetherColors.primary,
            ),
            title: error == null
                ? tr(context, uz: 'Hozircha tinch', en: 'All quiet for now')
                : tr(context, uz: 'Yuklab bo‘lmadi', en: 'Couldn’t load'),
            subtitle: error == null
                ? tr(
                    context,
                    uz: 'Juftingiz xabar yozsa yoki kundalikka biror narsa '
                        'qo‘shsa, shu yerda ko‘rasiz.',
                    en: 'When your partner writes to you or adds to the diary, '
                        'you’ll see it here.',
                  )
                : friendlyError(context, error),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: groups.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _NotificationTile(
        group: groups[index],
        partnerName: partnerName ??
            tr(context, uz: 'Juftingiz', en: 'Your partner'),
        onTap: () => onOpen(groups[index].kind),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.group,
    required this.partnerName,
    required this.onTap,
  });

  final NotificationGroup group;
  final String partnerName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final many = group.count > 1;
    final (icon, title) = switch (group.kind) {
      AppNotificationKind.message => (
        Icons.chat_bubble_rounded,
        many
            ? tr(
                context,
                uz: '${group.count} ta yangi xabar',
                en: '${group.count} new messages',
              )
            : tr(context, uz: 'Yangi xabar', en: 'New message'),
      ),
      AppNotificationKind.diary => (
        Icons.menu_book_rounded,
        many
            ? tr(
                context,
                uz: 'Kundalikda ${group.count} ta yangi yozuv',
                en: '${group.count} new diary entries',
              )
            : tr(
                context,
                uz: 'Kundalikda yangi yozuv',
                en: 'New diary entry',
              ),
      ),
      AppNotificationKind.question => (
        Icons.question_answer_rounded,
        tr(
          context,
          uz: 'Kun savoliga javob berdi',
          en: 'Answered the question of the day',
        ),
      ),
      AppNotificationKind.date => (
        Icons.event_rounded,
        tr(context, uz: 'Muhim sana qo‘shdi', en: 'Added an important date'),
      ),
      AppNotificationKind.thinking => (
        Icons.favorite_rounded,
        many
            ? tr(
                context,
                uz: 'Sizni ${group.count} marta o‘yladi',
                en: 'Thought of you ${group.count} times',
              )
            : tr(context, uz: 'Sizni o‘yladi', en: 'Thought of you'),
      ),
      AppNotificationKind.wish => (
        Icons.auto_awesome_rounded,
        tr(
          context,
          uz: 'Orzular ro‘yxatini yangiladi',
          en: 'Updated the wish list',
        ),
      ),
      AppNotificationKind.other => (
        Icons.notifications_rounded,
        tr(context, uz: 'Yangilik', en: 'Update'),
      ),
    };
    final isNew = group.unread > 0;

    return GlassCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: TogetherColors.primary.withValues(
            alpha: isNew ? 0.2 : 0.1,
          ),
          child: Icon(icon, color: TogetherColors.primary, size: 20),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: isNew ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        subtitle: Text(
          '$partnerName · ${formatWhen(context, group.latest)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
        trailing: isNew
            ? Semantics(
                label: tr(context, uz: 'O‘qilmagan', en: 'Unread'),
                child: const CircleAvatar(
                  radius: 5,
                  backgroundColor: TogetherColors.primary,
                ),
              )
            : null,
      ),
    );
  }
}

/// "14:05", "yesterday 14:05" or "3.11.2026".
String formatWhen(BuildContext context, DateTime time, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final day = DateUtils.dateOnly(time);
  final clock = DateFormat('HH:mm').format(time);
  final daysAgo = DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(day.year, day.month, day.day))
      .inDays;
  if (daysAgo <= 0) return clock;
  if (daysAgo == 1) {
    return tr(context, uz: 'kecha $clock', en: 'yesterday $clock');
  }
  return DateFormat('dd.MM.yyyy').format(time);
}
