import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_errors.dart';
import '../../core/localization.dart';
import '../../core/theme/together_colors.dart';
import '../../core/theme/together_glass.dart';
import '../../core/widgets/empty_state_widget.dart';
import '../../core/widgets/glass_button.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/glass_text_field.dart';
import 'daily_question_controller.dart';

String questionText(BuildContext context, DailyQuestion question) =>
    tr(context, uz: question.uz, en: question.en);

/// The card on the first tab. It takes no room until there is a question.
class DailyQuestionCard extends StatelessWidget {
  const DailyQuestionCard({
    super.key,
    required this.controller,
    required this.partnerName,
    required this.onOpen,
  });

  final DailyQuestionController controller;
  final String partnerName;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final question = controller.today;
        if (question == null) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final yourTurn = !question.isAnswered;
        final status = question.isOpen
            ? tr(
                context,
                uz: 'Ikkala javob ochildi, o‘qing',
                en: 'Both answers are open, take a look',
              )
            : question.isAnswered
            ? tr(
                context,
                uz: '$partnerName javobini kutyapsiz',
                en: 'Waiting for $partnerName’s answer',
              )
            : question.partnerAnswered
            ? tr(
                context,
                uz: '$partnerName javob berdi, endi navbat sizda',
                en: '$partnerName has answered, now it’s your turn',
              )
            : tr(context, uz: 'Javobingizni yozing', en: 'Write your answer');
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GlassCard(
            onTap: onOpen,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr(
                          context,
                          uz: 'Kun savoli',
                          en: 'Question of the day',
                        ),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.textTheme.bodySmall?.color,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        questionText(context, question),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        status,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: yourTurn ? TogetherColors.primary : null,
                          fontWeight: yourTurn ? FontWeight.w700 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Today's question, and under it the ones from earlier days.
class DailyQuestionScreen extends StatefulWidget {
  const DailyQuestionScreen({
    super.key,
    required this.controller,
    required this.partnerName,
  });

  final DailyQuestionController controller;
  final String partnerName;

  @override
  State<DailyQuestionScreen> createState() => _DailyQuestionScreenState();
}

class _DailyQuestionScreenState extends State<DailyQuestionScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.reload());
    widget.controller.openHistory();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600) widget.controller.loadMore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, uz: 'Kun savoli', en: 'Question of the day')),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            if (controller.isFirstLoad) {
              return const Center(child: CircularProgressIndicator());
            }
            final today = controller.today;
            final history = controller.history;
            return RefreshIndicator(
              onRefresh: controller.reload,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 700),
                  child: ListView(
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
                      if (today != null)
                        _QuestionCard(
                          key: ValueKey(today.day),
                          question: today,
                          partnerName: widget.partnerName,
                          isToday: true,
                          onAnswer: (text) => controller.answer(today, text),
                          onOutdated: controller.reload,
                        )
                      else
                        EmptyStateWidget(
                          icon: const Icon(Icons.cloud_off_rounded, size: 44),
                          title: tr(
                            context,
                            uz: 'Savol ochilmadi',
                            en: 'The question did not open',
                          ),
                          subtitle: controller.error == null
                              ? null
                              : friendlyError(context, controller.error!),
                          actionLabel: tr(
                            context,
                            uz: 'Qayta urinish',
                            en: 'Try again',
                          ),
                          onAction: controller.reload,
                        ),
                      if (history.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 28, 4, 12),
                          child: Text(
                            tr(
                              context,
                              uz: 'Avvalgi savollar',
                              en: 'Earlier questions',
                            ),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        for (final question in history)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _QuestionCard(
                              key: ValueKey(question.day),
                              question: question,
                              partnerName: widget.partnerName,
                              isToday: false,
                              onAnswer: (text) =>
                                  controller.answer(question, text),
                              onOutdated: controller.reload,
                            ),
                          ),
                        if (controller.hasMore)
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _QuestionCard extends StatefulWidget {
  const _QuestionCard({
    super.key,
    required this.question,
    required this.partnerName,
    required this.isToday,
    required this.onAnswer,
    required this.onOutdated,
  });

  final DailyQuestion question;
  final String partnerName;
  final bool isToday;
  final Future<void> Function(String text) onAnswer;

  /// The answer was refused, so the page may be behind the server.
  final Future<void> Function() onOutdated;

  @override
  State<_QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<_QuestionCard> {
  late final _text = TextEditingController(text: widget.question.myAnswer);
  late bool _writing = widget.isToday && !widget.question.isAnswered;
  bool _saving = false;

  @override
  void didUpdateWidget(_QuestionCard old) {
    super.didUpdateWidget(old);
    // Once both answers are open there is nothing left to write.
    if (widget.question.isOpen) _writing = false;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_text.text.trim().isEmpty || _saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _saving = true);
    try {
      await widget.onAnswer(_text.text);
      if (mounted) setState(() => _writing = false);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(friendlyError(context, error))));
      if (!isNetworkError(error)) unawaited(widget.onOutdated());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final question = widget.question;
    final theme = Theme.of(context);
    final partner = widget.partnerName;
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.isToday
                ? tr(context, uz: 'Bugun', en: 'Today')
                : DateFormat('dd.MM.yyyy').format(question.day),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          Text(
            questionText(context, question),
            style:
                (widget.isToday
                        ? theme.textTheme.headlineSmall
                        : theme.textTheme.titleMedium)
                    ?.copyWith(fontWeight: FontWeight.w700, height: 1.3),
          ),
          const SizedBox(height: 14),
          if (_writing)
            ..._editor(context)
          else if (question.myAnswer case final mine?) ...[
            _Answer(
              name: tr(context, uz: 'Siz', en: 'You'),
              text: mine,
              color: TogetherColors.primary,
              onEdit: question.isOpen
                  ? null
                  : () => setState(() {
                      _text.text = mine;
                      _writing = true;
                    }),
            ),
            const SizedBox(height: 10),
            if (question.partnerAnswer case final theirs?)
              _Answer(name: partner, text: theirs, color: TogetherColors.accent)
            else
              _Hint(
                icon: Icons.hourglass_empty_rounded,
                text: tr(
                  context,
                  uz:
                      '$partner hali javob bermadi. Javob bergach, ikkala '
                      'javob birga ochiladi.',
                  en:
                      '$partner has not answered yet. Both answers open '
                      'together once they do.',
                ),
              ),
          ] else ...[
            _Hint(
              icon: Icons.lock_outline_rounded,
              text: tr(
                context,
                uz: '$partner javob bergan. Siz ham yozsangiz, ochiladi.',
                en: '$partner has answered. It opens once you write too.',
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: GlassButton(
                variant: GlassButtonVariant.secondary,
                size: GlassButtonSize.small,
                onPressed: () => setState(() => _writing = true),
                child: Text(tr(context, uz: 'Javob yozish', en: 'Answer')),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _editor(BuildContext context) {
    final partner = widget.partnerName;
    return [
      GlassTextField(
        controller: _text,
        hint: tr(context, uz: 'Javobingiz', en: 'Your answer'),
        keyboardType: TextInputType.multiline,
        textInputAction: TextInputAction.newline,
        textCapitalization: TextCapitalization.sentences,
        maxLines: 4,
        maxLength: 2000,
        enabled: !_saving,
      ),
      const SizedBox(height: 4),
      _Hint(
        icon: Icons.lock_outline_rounded,
        text: widget.question.partnerAnswered
            ? tr(
                context,
                uz:
                    '$partner javob bergan. Siz yozishingiz bilan ikkala javob '
                    'ochiladi.',
                en:
                    '$partner has answered. Both answers open as soon as you '
                    'write yours.',
              )
            : tr(
                context,
                uz: '$partner javobingizni o‘zi ham yozgandan keyin ko‘radi.',
                en: '$partner sees your answer after writing their own.',
              ),
      ),
      const SizedBox(height: 14),
      ListenableBuilder(
        listenable: _text,
        builder: (context, _) => GlassButton(
          expanded: true,
          isLoading: _saving,
          onPressed: _text.text.trim().isEmpty ? null : _save,
          child: Text(tr(context, uz: 'Saqlash', en: 'Save')),
        ),
      ),
    ];
  }
}

class _Answer extends StatelessWidget {
  const _Answer({
    required this.name,
    required this.text,
    required this.color,
    this.onEdit,
  });

  final String name;
  final String text;
  final Color color;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(TogetherGlass.radiusSmall),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (onEdit != null)
                IconButton(
                  tooltip: tr(context, uz: 'Tahrirlash', en: 'Edit'),
                  visualDensity: VisualDensity.compact,
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(
            text,
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: style?.color),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }
}
