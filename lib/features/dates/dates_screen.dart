import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/glass_card.dart';
import 'date_editor.dart';
import 'important_date.dart';

IconData dateIcon(DateKind kind) => switch (kind) {
  DateKind.birthday => Icons.cake_rounded,
  DateKind.anniversary => Icons.favorite_rounded,
  DateKind.other => Icons.event_rounded,
};

/// "Bugun", "Ertaga", "12 kun qoldi", or how long ago a single day was.
String countdown(BuildContext context, ImportantDate date, DateTime now) {
  final days = date.daysLeft(now);
  if (days == 0) return tr(context, uz: 'Bugun', en: 'Today');
  if (days == 1) return tr(context, uz: 'Ertaga', en: 'Tomorrow');
  if (days > 1) return tr(context, uz: '$days kun qoldi', en: 'In $days days');
  return days == -1
      ? tr(context, uz: 'Kecha edi', en: 'Yesterday')
      : tr(context, uz: '${-days} kun o‘tdi', en: '${-days} days ago');
}

String _details(BuildContext context, ImportantDate date, DateTime now) {
  final day = DateFormat('dd.MM.yyyy').format(date.next(now) ?? date.date);
  final years = date.yearsOn(now);
  if (years == null) return day;
  final count = date.kind == DateKind.birthday
      ? tr(context, uz: '$years yosh', en: 'turns $years')
      : tr(
          context,
          uz: '$years yil',
          en: years == 1 ? '1 year' : '$years years',
        );
  return '$day · $count';
}

/// The card on the first tab: the nearest day, or an invitation to add one.
class DatesCard extends StatelessWidget {
  const DatesCard({
    super.key,
    required this.controller,
    required this.onOpen,
    this.now = DateTime.now,
  });

  final DatesController controller;
  final VoidCallback onOpen;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.isLoaded) return const SizedBox.shrink();
        final today = now();
        final nearest = ImportantDate.sorted(
          controller.items,
          today,
        ).where((date) => date.next(today) != null).firstOrNull;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GlassCard(
            onTap: onOpen,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: nearest == null
                ? _DateRow(
                    icon: Icons.event_rounded,
                    title: tr(context, uz: 'Muhim sanalar', en: 'Our dates'),
                    subtitle: tr(
                      context,
                      uz: 'Tug‘ilgan kun yoki yillikni qo‘shing',
                      en: 'Add a birthday or an anniversary',
                    ),
                    trailing: const Icon(Icons.add_rounded),
                  )
                : _DateRow(
                    icon: dateIcon(nearest.kind),
                    title: nearest.title,
                    subtitle: _details(context, nearest, today),
                    trailing: _Countdown(date: nearest, now: today),
                  ),
          ),
        );
      },
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.date, required this.now});

  final ImportantDate date;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final days = date.daysLeft(now);
    final soon = days >= 0 && days <= 7;
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 120),
      child: Text(
        countdown(context, date, now),
        textAlign: TextAlign.end,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: soon
              ? theme.colorScheme.primary
              : days < 0
              ? theme.textTheme.bodySmall?.color
              : null,
        ),
      ),
    );
  }
}

class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        CircleAvatar(
          radius: 21,
          backgroundColor: TogetherColors.primary.withValues(alpha: 0.14),
          child: Icon(icon, size: 22, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        const SizedBox(width: 8),
        trailing,
      ],
    );
  }
}

/// All the dates of the two people.
class DatesScreen extends StatelessWidget {
  const DatesScreen({
    super.key,
    required this.controller,
    this.now = DateTime.now,
  });

  final DatesController controller;
  final DateTime Function() now;

  void _edit(BuildContext context, [ImportantDate? date]) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DateEditorScreen(controller: controller, date: date),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, uz: 'Muhim sanalar', en: 'Our dates')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'date-add',
        onPressed: () => _edit(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr(context, uz: 'Sana qo‘shish', en: 'Add a date')),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                if (controller.isFirstLoad) {
                  return const Center(child: CircularProgressIndicator());
                }
                return RefreshIndicator(
                  onRefresh: controller.reload,
                  child: _list(context),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final today = now();
    final dates = ImportantDate.sorted(controller.items, today);
    if (dates.isEmpty) {
      final error = controller.error;
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 96),
        children: [
          if (error != null)
            EmptyStateWidget(
              icon: const Icon(Icons.cloud_off_rounded),
              title: tr(
                context,
                uz: 'Sanalar ochilmadi',
                en: 'The dates did not open',
              ),
              subtitle: friendlyError(context, error),
              actionLabel: tr(context, uz: 'Qayta urinish', en: 'Try again'),
              onAction: controller.reload,
            )
          else
            EmptyStateWidget(
              icon: const Icon(Icons.event_rounded),
              title: tr(context, uz: 'Hali sana yo‘q', en: 'No dates yet'),
              subtitle: tr(
                context,
                uz:
                    'Tug‘ilgan kun, yillik yoki kutayotgan kuningizni '
                    'qo‘shing. Uni ikkovingiz ham ko‘rasiz.',
                en:
                    'Add a birthday, an anniversary or a day you look forward '
                    'to. Both of you see it.',
              ),
            ),
        ],
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: dates.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final date = dates[index];
        return GlassCard(
          key: ValueKey(date.id),
          onTap: () => _edit(context, date),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: _DateRow(
            icon: dateIcon(date.kind),
            title: date.title,
            subtitle: _details(context, date, today),
            trailing: _Countdown(date: date, now: today),
          ),
        );
      },
    );
  }
}
