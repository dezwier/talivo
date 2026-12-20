import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_question_payload.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_motion.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_style.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_tile.dart';

/// Multiple choice: one tile per choice; the right one turns green, a wrong one red.
class QuestionMcqBody extends StatelessWidget {
  const QuestionMcqBody({
    super.key,
    required this.choices,
    required this.selectedId,
    required this.wrongId,
    required this.solved,
    required this.correctId,
    required this.onTap,
    required this.ticks,
  });

  final QuestionTicks ticks;
  final List<QuestionChoice> choices;
  final String? selectedId;
  final String? wrongId;
  final bool solved;
  final String correctId;
  final ValueChanged<String> onTap;

  static String choiceKey(String id) => 'question-choice-$id';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, choice) in choices.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: QuestionFeedback(
              popTick: ticks.pop(tileKey(choice.id)),
              shakeTick: ticks.shake(tileKey(choice.id)),
              burst: true,
              child: QuestionTile(
                tapKey: ValueKey<String>(choiceKey(choice.id)),
                fill: _fill(scheme, choice.id),
                border: _border(choice.id),
                badge: String.fromCharCode(0x41 + i),
                trailingIcon: _icon(choice.id),
                trailingColor: _icon(choice.id) == Icons.check_circle_rounded ? kQuestionCorrectTint : Colors.red,
                onTap: solved ? null : () => onTap(choice.id),
                child: QuestionText(choice.text),
              ),
            ),
          ),
      ],
    );
  }

  /// The [QuestionTicks] tile of choice [id].
  static String tileKey(String id) => 'mcq:$id';

  IconData? _icon(String id) {
    if (solved && id == correctId) return Icons.check_circle_rounded;
    if (wrongId == id) return Icons.cancel_rounded;
    return null;
  }

  BorderSide _border(String id) {
    if (solved && id == correctId) return BorderSide(color: kQuestionCorrectTint.withValues(alpha: 0.8), width: 1.6);
    if (wrongId == id) return const BorderSide(color: Colors.red, width: 1.4);
    return BorderSide.none;
  }

  Color _fill(ColorScheme scheme, String id) {
    if (solved && id == correctId) return questionCorrectFill(scheme);
    if (wrongId == id) return questionWrongFill(scheme);
    if (selectedId == id) return scheme.secondaryContainer;
    return scheme.surfaceContainerHighest;
  }
}

/// Match: tap a left cell and a right cell that belong together.
class QuestionMatchBody extends StatelessWidget {
  const QuestionMatchBody({
    super.key,
    required this.pairs,
    required this.rightOptions,
    required this.selectedLeft,
    required this.selectedRight,
    required this.wrongLeft,
    required this.wrongRight,
    required this.matchedLefts,
    required this.hint,
    required this.onLeft,
    required this.onRight,
    required this.ticks,
  });

  final QuestionTicks ticks;

  final List<QuestionPair> pairs;
  final List<String> rightOptions;
  final String? selectedLeft;
  final String? selectedRight;
  final String? wrongLeft;
  final String? wrongRight;
  final Set<String> matchedLefts;
  final String hint;
  final ValueChanged<String> onLeft;
  final ValueChanged<String> onRight;

  static String leftKey(String label) => 'question-match-left-$label';

  static String rightKey(String label) => 'question-match-right-$label';

  /// The [QuestionTicks] tiles of a left and a right cell.
  static String leftTile(String label) => 'L:$label';
  static String rightTile(String label) => 'R:$label';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(hint, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final pair in pairs)
                    _chip(
                      context,
                      tile: leftTile(pair.left),
                      key: ValueKey<String>(leftKey(pair.left)),
                      label: pair.left,
                      state: _state(
                        selected: selectedLeft == pair.left,
                        wrong: wrongLeft == pair.left,
                        done: matchedLefts.contains(pair.left),
                      ),
                      onTap: () => onLeft(pair.left),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final right in rightOptions)
                    _chip(
                      context,
                      tile: rightTile(right),
                      key: ValueKey<String>(rightKey(right)),
                      label: right,
                      state: _state(
                        selected: selectedRight == right,
                        wrong: wrongRight == right,
                        done: pairs.any((p) => matchedLefts.contains(p.left) && p.right == right),
                      ),
                      onTap: () => onRight(right),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  _MatchChipState _state({required bool selected, required bool wrong, required bool done}) {
    if (done) return _MatchChipState.done;
    if (wrong) return _MatchChipState.wrong;
    if (selected) return _MatchChipState.selected;
    return _MatchChipState.idle;
  }

  Widget _chip(
    BuildContext context, {
    required String tile,
    required Key key,
    required String label,
    required _MatchChipState state,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final fill = switch (state) {
      _MatchChipState.done => questionCorrectFill(scheme),
      _MatchChipState.wrong => questionWrongFill(scheme),
      _MatchChipState.selected => questionSelectedFill(scheme),
      _MatchChipState.idle => scheme.surfaceContainerHighest,
    };
    final border = switch (state) {
      _MatchChipState.selected => const BorderSide(color: kQuestionSelectGold, width: 1.8),
      _MatchChipState.wrong => const BorderSide(color: Colors.red, width: 1.4),
      _MatchChipState.done => BorderSide(color: kQuestionCorrectTint.withValues(alpha: 0.7), width: 1.4),
      _MatchChipState.idle => BorderSide.none,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: QuestionFeedback(
        popTick: ticks.pop(tile),
        shakeTick: ticks.shake(tile),
        burst: true,
        child: QuestionTile(
          key: key,
          fill: fill,
          border: border,
          onTap: state == _MatchChipState.done ? null : onTap,
          child: QuestionText(label),
        ),
      ),
    );
  }
}

enum _MatchChipState { idle, selected, wrong, done }

/// One token of an order question; [id] tells equal words apart.
class QuestionOrderPiece {
  const QuestionOrderPiece(this.id, this.text);

  final int id;
  final String text;
}

/// Order: tap the words from the bank into the sentence; tap a placed word to put it back.
class QuestionOrderBody extends StatelessWidget {
  const QuestionOrderBody({
    super.key,
    required this.bank,
    required this.built,
    required this.hint,
    required this.onBankTap,
    required this.onBuiltTap,
    required this.ticks,
  });

  final QuestionTicks ticks;

  final List<QuestionOrderPiece> bank;
  final List<QuestionOrderPiece> built;
  final String hint;
  final ValueChanged<int> onBankTap;
  final ValueChanged<int> onBuiltTap;

  static String bankKey(int id) => 'question-order-bank-$id';

  static String builtKey(int id) => 'question-order-built-$id';

  /// The [QuestionTicks] tile of the whole question: pops when right, shakes when wrong.
  static const tile = 'order';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(hint, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        QuestionFeedback(
          popTick: ticks.pop(tile),
          shakeTick: ticks.shake(tile),
          burst: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The sentence being built, on a line, so it reads as a sentence.
              Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: scheme.outlineVariant, width: 1.2)),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final entry in built.asMap().entries)
                      QuestionTile(
                        key: ValueKey<String>(builtKey(entry.value.id)),
                        compact: true,
                        fill: scheme.secondaryContainer,
                        onTap: () => onBuiltTap(entry.key),
                        child: QuestionText(entry.value.text),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final entry in bank.asMap().entries)
                    QuestionTile(
                      key: ValueKey<String>(bankKey(entry.value.id)),
                      compact: true,
                      fill: scheme.surfaceContainerHighest,
                      onTap: () => onBankTap(entry.key),
                      child: QuestionText(entry.value.text),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
