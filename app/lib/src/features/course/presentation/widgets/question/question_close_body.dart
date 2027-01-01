import 'dart:math' show max;

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/presentation/widgets/question/question_motion.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_style.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/reading_help.dart';
import 'package:archipelago/src/features/learn/presentation/cloze_evaluation.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helper.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// A fill-in question's Reveal, Hint and Enter where they sit outside its card (in a lesson, under
/// the card, above the keyboard, as a vocab exercise's): the question sets them while it waits for
/// its answer ([open]), the row under the card reads them.
class QuestionCloseActions extends ChangeNotifier {
  bool _open = false;
  bool _canSubmit = false;
  VoidCallback _onReveal = _none;
  VoidCallback _onHint = _none;
  VoidCallback _onEnter = _none;

  static void _none() {}

  /// A fill-in question waits for its answer.
  bool get open => _open;

  /// Something is typed.
  bool get canSubmit => _canSubmit;

  void reveal() => _onReveal();
  void hint() => _onHint();
  void enter() => _onEnter();

  void set({
    required bool open,
    required bool canSubmit,
    required VoidCallback onReveal,
    required VoidCallback onHint,
    required VoidCallback onEnter,
  }) {
    _onReveal = onReveal;
    _onHint = onHint;
    _onEnter = onEnter;
    if (open == _open && canSubmit == _canSubmit) return;
    _open = open;
    _canSubmit = canSubmit;
    notifyListeners();
  }
}

/// Fill in the blank: the sentence with its `___` as a field typed into, then Reveal, Hint and
/// Enter (unless [showActions] is off: they sit outside the card, [QuestionCloseActions]).
class QuestionCloseBody extends StatelessWidget {
  const QuestionCloseBody({
    super.key,
    required this.sentence,
    required this.correctAnswer,
    required this.controller,
    required this.focusNode,
    required this.solved,
    required this.wrong,
    required this.onSubmitted,
    required this.onHint,
    required this.onReveal,
    this.popTick = 0,
    this.shakeTick = 0,
    this.showActions = true,
  });

  final bool showActions;

  /// Bumped when the answer is right (pop) or a wrong one is entered (shake).
  final int popTick;
  final int shakeTick;

  static const _blank = '___';
  static const inputKey = 'question-close-input';
  static const revealKey = 'question-close-reveal';
  static const hintKey = 'question-close-hint';
  static const submitKey = 'question-close-submit';

  final String sentence;
  final String correctAnswer;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool solved;
  final bool wrong;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onHint;
  final VoidCallback onReveal;

  /// Whether what is typed goes in the reading's gap, not the sentence's: the learner answers
  /// in Latin letters, and the card reads both the sentence and the answer ([ReadingHelp]).
  bool _typesReading(BuildContext context) =>
      !solved &&
      controller.text.trim().isNotEmpty &&
      ReadingHelp.isLatin(controller.text) &&
      ReadingHelp.of(context, sentence) != null &&
      ReadingHelp.of(context, correctAnswer) != null;

  /// How the sentence is read in Latin letters ([ReadingHelp]). Its gap holds what the learner
  /// types in Latin letters, and the answer's reading once the question is solved.
  String? _reading(BuildContext context) {
    final reading = ReadingHelp.of(context, sentence);
    if (reading == null) return null;
    if (_typesReading(context)) return reading.replaceFirst(_blank, controller.text.trim());
    if (!solved) return reading;
    final answer = ReadingHelp.of(context, correctAnswer);
    return answer == null ? reading : reading.replaceFirst(_blank, answer);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.titleMedium;
    final blankAt = sentence.indexOf(_blank);
    final before = blankAt < 0 ? sentence : sentence.substring(0, blankAt);
    final after = blankAt < 0 ? '' : sentence.substring(blankAt + _blank.length);
    final fill = wrong
        ? questionWrongFill(scheme)
        : solved
            ? questionCorrectFill(scheme)
            : scheme.surfaceContainerHighest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuestionFeedback(
          popTick: popTick,
          shakeTick: shakeTick,
          burst: true,
          child: Material(
            color: fill,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Column(
                children: [
                  ListenableBuilder(
                    listenable: Listenable.merge([controller, focusNode]),
                    builder: (context, _) {
                      final typed = solved
                          ? correctAnswer
                          : _typesReading(context)
                              ? ''
                              : controller.text;
                      final reading = _reading(context);
                      final blankLength = max(normalizeClozeText(correctAnswer).characters.length, 3);
                      final underline = wrong
                          ? Colors.red
                          : focusNode.hasFocus
                              ? scheme.primary
                              : scheme.outline;
                      final line = GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: solved ? null : () => focusNode.requestFocus(),
                        child: Text.rich(
                          TextSpan(
                            style: style,
                            children: [
                              if (before.trim().isNotEmpty) TextSpan(text: '${before.trim()} '),
                              WidgetSpan(
                                alignment: PlaceholderAlignment.baseline,
                                baseline: TextBaseline.alphabetic,
                                child: _BlankField(
                                  text: typed,
                                  blankLength: blankLength,
                                  style: style,
                                  outline: underline,
                                ),
                              ),
                              if (after.trim().isNotEmpty) TextSpan(text: ' ${after.trim()}'),
                            ],
                          ),
                          textAlign: TextAlign.center,
                          strutStyle: style == null ? null : StrutStyle.fromTextStyle(style, forceStrutHeight: true),
                          textHeightBehavior: const TextHeightBehavior(
                            applyHeightToFirstAscent: false,
                            applyHeightToLastDescent: false,
                            leadingDistribution: TextLeadingDistribution.even,
                          ),
                        ),
                      );
                      if (reading == null || style == null) return line;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [line, ReadingLine(reading, base: style)],
                      );
                    },
                  ),
                  IgnorePointer(
                    child: Opacity(
                      opacity: 0,
                      child: SizedBox(
                        width: 1,
                        height: 1,
                        child: TextField(
                          key: const ValueKey<String>(inputKey),
                          controller: controller,
                          focusNode: focusNode,
                          enabled: !solved,
                          autofocus: !solved,
                          autocorrect: false,
                          enableSuggestions: false,
                          enableInteractiveSelection: false,
                          textInputAction: TextInputAction.done,
                          onSubmitted: onSubmitted,
                          scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 180),
                          decoration: const InputDecoration.collapsed(hintText: ''),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!solved && showActions) ...[
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => _CloseActionButtons(
              canSubmit: controller.text.trim().isNotEmpty,
              revealLabel: l10n.questionCloseReveal,
              hintLabel: l10n.questionCloseHint,
              enterLabel: l10n.questionCloseEnter,
              onReveal: onReveal,
              onHint: onHint,
              onEnter: () => onSubmitted(controller.text),
            ),
          ),
        ],
      ],
    );
  }
}

class _CloseActionButtons extends StatelessWidget {
  const _CloseActionButtons({
    required this.canSubmit,
    required this.revealLabel,
    required this.hintLabel,
    required this.enterLabel,
    required this.onReveal,
    required this.onHint,
    required this.onEnter,
  });

  final bool canSubmit;
  final String revealLabel;
  final String hintLabel;
  final String enterLabel;
  final VoidCallback onReveal;
  final VoidCallback onHint;
  final VoidCallback onEnter;

  ButtonStyle _tonalStyle(BuildContext context, {required Color iconColor}) {
    final colorScheme = Theme.of(context).colorScheme;
    return OutlinedButton.styleFrom(
      backgroundColor: colorScheme.surfaceContainerHigh,
      foregroundColor: colorScheme.onSurfaceVariant,
      iconColor: iconColor,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      minimumSize: const Size(0, 48),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      side: BorderSide(color: colorScheme.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final revealIconColor = colorScheme.secondary.withValues(alpha: 0.82);
    const hintIconColor = Color(0xFFAE8E2D);
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const ValueKey<String>(QuestionCloseBody.revealKey),
            onPressed: onReveal,
            style: _tonalStyle(context, iconColor: revealIconColor),
            icon: const Icon(Icons.visibility_outlined),
            label: Text(revealLabel),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            key: const ValueKey<String>(QuestionCloseBody.hintKey),
            onPressed: onHint,
            style: _tonalStyle(context, iconColor: hintIconColor),
            icon: const Icon(Icons.lightbulb_outline),
            label: Text(hintLabel),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.icon(
            key: const ValueKey<String>(QuestionCloseBody.submitKey),
            onPressed: canSubmit ? onEnter : null,
            style: exerciseEnterButtonStyle(context).copyWith(
              visualDensity: VisualDensity.standard,
              minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
            ),
            icon: const Icon(Icons.keyboard_return),
            label: Text(enterLabel),
          ),
        ),
      ],
    );
  }
}

class _BlankField extends StatelessWidget {
  const _BlankField({
    required this.text,
    required this.blankLength,
    required this.style,
    required this.outline,
  });

  final String text;
  final int blankLength;
  final TextStyle? style;
  final Color outline;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      key: const ValueKey<String>('question-close-blank'),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: outline, width: 1.4))),
      child: Text(text.isEmpty ? ' ' * blankLength : text, style: style),
    );
  }
}
