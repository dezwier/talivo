import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_markdown.dart';

const Color kQuizCorrectTint = Color(0xFF5F9F74);
const Color kQuizSelectGold = Color.fromARGB(255, 223, 175, 17);

Color quizCorrectFill(ColorScheme scheme) {
  return Color.alphaBlend(
    kQuizCorrectTint.withValues(alpha: 0.22),
    scheme.surfaceContainerHighest,
  );
}

Color quizWrongFill(ColorScheme scheme) {
  return Color.alphaBlend(
    Colors.red.withValues(alpha: 0.22),
    scheme.surfaceContainerHighest,
  );
}

Color quizSelectedFill(ColorScheme scheme) {
  return Color.alphaBlend(
    kQuizSelectGold.withValues(alpha: 0.48),
    scheme.surfaceContainerHighest,
  );
}

class QuizMcqBody extends StatelessWidget {
  const QuizMcqBody({
    super.key,
    required this.choices,
    required this.selectedId,
    required this.wrongId,
    required this.solved,
    required this.correctId,
    required this.onTap,
  });

  final List<GrammarArticleQuizChoice> choices;
  final String? selectedId;
  final String? wrongId;
  final bool solved;
  final String correctId;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final choice in choices) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: _fill(scheme, choice.id),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                key: ValueKey<String>(
                    'grammar-article-quiz-choice-${choice.id}'),
                onTap: solved ? null : () => onTap(choice.id),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  child: Center(
                    child: QuizMarkdown(choice.text),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Color _fill(ColorScheme scheme, String id) {
    if (solved && id == correctId) {
      return quizCorrectFill(scheme);
    }
    if (wrongId == id) {
      return quizWrongFill(scheme);
    }
    if (selectedId == id) {
      return scheme.secondaryContainer;
    }
    return scheme.surfaceContainerHighest;
  }
}

class QuizMatchBody extends StatelessWidget {
  const QuizMatchBody({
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
  });

  final List<GrammarArticleQuizPair> pairs;
  final List<String> rightOptions;
  final String? selectedLeft;
  final String? selectedRight;
  final String? wrongLeft;
  final String? wrongRight;
  final Set<String> matchedLefts;
  final String hint;
  final ValueChanged<String> onLeft;
  final ValueChanged<String> onRight;

  static String leftKey(String label) =>
      'grammar-article-quiz-match-left-$label';

  static String rightKey(String label) =>
      'grammar-article-quiz-match-right-$label';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          hint,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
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
                      key: ValueKey<String>(rightKey(right)),
                      label: right,
                      state: _state(
                        selected: selectedRight == right,
                        wrong: wrongRight == right,
                        done: pairs.any(
                          (p) =>
                              matchedLefts.contains(p.left) && p.right == right,
                        ),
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

  _MatchChipState _state({
    required bool selected,
    required bool wrong,
    required bool done,
  }) {
    if (done) return _MatchChipState.done;
    if (wrong) return _MatchChipState.wrong;
    if (selected) return _MatchChipState.selected;
    return _MatchChipState.idle;
  }

  Widget _chip(
    BuildContext context, {
    required Key key,
    required String label,
    required _MatchChipState state,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final fill = switch (state) {
      _MatchChipState.done => quizCorrectFill(scheme),
      _MatchChipState.wrong => quizWrongFill(scheme),
      _MatchChipState.selected => quizSelectedFill(scheme),
      _MatchChipState.idle => scheme.surfaceContainerHighest,
    };
    final border = switch (state) {
      _MatchChipState.selected => const BorderSide(
          color: kQuizSelectGold,
          width: 1.8,
        ),
      _MatchChipState.wrong => const BorderSide(color: Colors.red, width: 1.4),
      _MatchChipState.done => BorderSide(
          color: kQuizCorrectTint.withValues(alpha: 0.7),
          width: 1.4,
        ),
      _MatchChipState.idle => BorderSide.none,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        key: key,
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: border,
        ),
        child: InkWell(
          onTap: state == _MatchChipState.done ? null : onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Center(
              child: QuizMarkdown(label),
            ),
          ),
        ),
      ),
    );
  }
}

enum _MatchChipState { idle, selected, wrong, done }

class QuizOrderPiece {
  const QuizOrderPiece(this.id, this.text);

  final int id;
  final String text;
}

class QuizOrderBody extends StatelessWidget {
  const QuizOrderBody({
    super.key,
    required this.bank,
    required this.built,
    required this.hint,
    required this.onBankTap,
    required this.onBuiltTap,
  });

  final List<QuizOrderPiece> bank;
  final List<QuizOrderPiece> built;
  final String hint;
  final ValueChanged<int> onBankTap;
  final ValueChanged<int> onBuiltTap;

  static String bankKey(int id) => 'grammar-article-quiz-order-bank-$id';

  static String builtKey(int id) => 'grammar-article-quiz-order-built-$id';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(hint,
            textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final entry in built.asMap().entries)
              ActionChip(
                key: ValueKey<String>(builtKey(entry.value.id)),
                label: QuizMarkdown(entry.value.text),
                onPressed: () => onBuiltTap(entry.key),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final entry in bank.asMap().entries)
              ActionChip(
                key: ValueKey<String>(bankKey(entry.value.id)),
                label: QuizMarkdown(entry.value.text),
                onPressed: () => onBankTap(entry.key),
              ),
          ],
        ),
      ],
    );
  }
}

class QuizQuestionFeedbackRow extends StatelessWidget {
  const QuizQuestionFeedbackRow({
    super.key,
    required this.liked,
    required this.disliked,
    required this.likeTooltip,
    required this.dislikeTooltip,
    required this.onLike,
    required this.onDislike,
  });

  final bool liked;
  final bool disliked;
  final String likeTooltip;
  final String dislikeTooltip;
  final VoidCallback onLike;
  final VoidCallback onDislike;

  @override
  Widget build(BuildContext context) {
    final grey =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          key: const ValueKey<String>('grammar-article-quiz-thumb-down'),
          onPressed: onDislike,
          tooltip: dislikeTooltip,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          color: grey,
          icon: Icon(
            disliked ? Icons.thumb_down : Icons.thumb_down_outlined,
          ),
        ),
        IconButton(
          key: const ValueKey<String>('grammar-article-quiz-thumb-up'),
          onPressed: onLike,
          tooltip: likeTooltip,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          color: grey,
          icon: Icon(
            liked ? Icons.thumb_up : Icons.thumb_up_outlined,
          ),
        ),
      ],
    );
  }
}

class QuizMarkdown extends StatelessWidget {
  const QuizMarkdown(this.data, {super.key, this.style});

  final String data;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return GrammarArticleMarkdownBody(
      data: data,
      selectable: false,
      centered: true,
      style: style ?? DefaultTextStyle.of(context).style,
    );
  }
}
