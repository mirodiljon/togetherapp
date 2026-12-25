import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/widgets/card_row.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/glass_card.dart';
import 'wish.dart';
import 'wish_editor.dart';

/// The card on the first tab: how many wishes there are and came true.
class WishesCard extends StatelessWidget {
  const WishesCard({super.key, required this.controller, required this.onOpen});

  final WishesController controller;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.isLoaded) return const SizedBox.shrink();
        final all = controller.items.length;
        final done = controller.items.where((wish) => wish.isDone).length;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GlassCard(
            onTap: onOpen,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: CardRow(
              icon: Icons.auto_awesome_rounded,
              title: tr(context, uz: 'Orzularimiz', en: 'Our wishes'),
              subtitle: switch ((all, done)) {
                (0, _) => tr(
                  context,
                  uz: 'Birga qilmoqchi bo‘lgan ishingizni yozing',
                  en: 'Write what you want to do together',
                ),
                (_, 0) => tr(
                  context,
                  uz: '$all ta orzu',
                  en: all == 1 ? '1 wish' : '$all wishes',
                ),
                _ => tr(
                  context,
                  uz: '$all ta orzudan $done tasi amalga oshdi',
                  en: '$done of $all came true',
                ),
              },
              trailing: Icon(
                all == 0 ? Icons.add_rounded : Icons.chevron_right_rounded,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Everything the two people want to do together.
class WishesScreen extends StatelessWidget {
  const WishesScreen({super.key, required this.controller});

  final WishesController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, uz: 'Orzularimiz', en: 'Our wishes')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'wish-add',
        onPressed: () => editWish(context, controller),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr(context, uz: 'Orzu qo‘shish', en: 'Add a wish')),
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
    final wishes = Wish.sorted(controller.items);
    if (wishes.isEmpty) {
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
                uz: 'Orzular ochilmadi',
                en: 'The wishes did not open',
              ),
              subtitle: friendlyError(context, error),
              actionLabel: tr(context, uz: 'Qayta urinish', en: 'Try again'),
              onAction: controller.reload,
            )
          else
            EmptyStateWidget(
              icon: const Icon(Icons.auto_awesome_rounded),
              title: tr(context, uz: 'Hali orzu yo‘q', en: 'No wishes yet'),
              subtitle: tr(
                context,
                uz:
                    'Birga borish, ko‘rish yoki o‘rganishni istagan narsangizni '
                    'yozing. Uni ikkovingiz ham ko‘rasiz.',
                en:
                    'Write what you want to see, visit or learn together. '
                    'Both of you see it.',
              ),
            ),
        ],
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      itemCount: wishes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) => _WishTile(
        key: ValueKey(wishes[index].id),
        wish: wishes[index],
        controller: controller,
      ),
    );
  }
}

class _WishTile extends StatefulWidget {
  const _WishTile({super.key, required this.wish, required this.controller});

  final Wish wish;
  final WishesController controller;

  @override
  State<_WishTile> createState() => _WishTileState();
}

class _WishTileState extends State<_WishTile> {
  /// Shown at once, while the server is still being told.
  bool? _ticked;

  Future<void> _tick(bool done) async {
    setState(() => _ticked = done);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.controller.save({'is_done': done}, id: widget.wish.id);
    } catch (error) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(friendlyError(context, error))));
    } finally {
      if (mounted) setState(() => _ticked = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wish = widget.wish;
    final done = _ticked ?? wish.isDone;
    final doneAt = wish.doneAt;
    return GlassCard(
      onTap: () => editWish(context, widget.controller, wish: wish),
      padding: const EdgeInsets.fromLTRB(6, 8, 16, 8),
      child: Row(
        children: [
          Checkbox(
            value: done,
            shape: const CircleBorder(),
            semanticLabel: tr(
              context,
              uz: '${wish.title}, amalga oshdi',
              en: '${wish.title}, came true',
            ),
            onChanged: _ticked == null ? (value) => _tick(value!) : null,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  wish.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: done ? theme.textTheme.bodySmall?.color : null,
                    decoration: done ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (done && doneAt != null)
                  Text(
                    tr(
                      context,
                      uz:
                          'Amalga oshdi · '
                          '${DateFormat('dd.MM.yyyy').format(doneAt)}',
                      en:
                          'Came true · '
                          '${DateFormat('dd.MM.yyyy').format(doneAt)}',
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
