import 'package:flutter/material.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_text_field.dart';
import 'wish.dart';

/// Adds a wish, or changes [wish], on a sheet over the list.
Future<void> editWish(
  BuildContext context,
  WishesController controller, {
  Wish? wish,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  constraints: const BoxConstraints(maxWidth: 560),
  builder: (_) => _WishEditor(controller: controller, wish: wish),
);

class _WishEditor extends StatefulWidget {
  const _WishEditor({required this.controller, this.wish});

  final WishesController controller;
  final Wish? wish;

  @override
  State<_WishEditor> createState() => _WishEditorState();
}

class _WishEditorState extends State<_WishEditor> {
  late final _title = TextEditingController(text: widget.wish?.title ?? '');
  bool _busy = false;
  bool _confirmsDelete = false;
  Object? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await action();
      if (mounted) navigator.pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wish = widget.wish;
    final title = _title.text.trim();
    final error = _error;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 +
            MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassTextField(
            controller: _title,
            enabled: !_busy,
            autofocus: wish == null,
            maxLength: 160,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            label: wish == null
                ? tr(context, uz: 'Yangi orzu', en: 'New wish')
                : tr(context, uz: 'Orzu', en: 'Wish'),
            hint: tr(
              context,
              uz: 'Masalan, Samarqandga birga borish',
              en: 'For example, see the sea together',
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                friendlyError(context, error),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          const SizedBox(height: 16),
          GlassButton(
            expanded: true,
            isLoading: _busy,
            onPressed: _busy || title.isEmpty
                ? null
                : () => _run(
                    () =>
                        widget.controller.save({'title': title}, id: wish?.id),
                  ),
            child: Text(tr(context, uz: 'Saqlash', en: 'Save')),
          ),
          if (wish != null)
            TextButton(
              // The second tap is the confirmation.
              onPressed: _busy
                  ? null
                  : _confirmsDelete
                  ? () => _run(() => widget.controller.delete(wish.id))
                  : () => setState(() => _confirmsDelete = true),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              child: Text(
                _confirmsDelete
                    ? tr(
                        context,
                        uz: 'Juftingizda ham o‘chadi. O‘chirilsinmi?',
                        en: 'It goes from your partner’s phone too. Delete?',
                      )
                    : tr(context, uz: 'O‘chirish', en: 'Delete'),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}
