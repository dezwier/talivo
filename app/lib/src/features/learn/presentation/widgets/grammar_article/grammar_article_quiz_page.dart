import 'dart:async' show unawaited;
import 'dart:math' show Random;

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_markdown.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/features/learn/utils/cloze_evaluation.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const Color _kQuizCorrectTint = Color(0xFF5F9F74);
const Color _kQuizSelectGold = Color.fromARGB(255, 223, 175, 17);

Color _quizCorrectFill(ColorScheme scheme) {
  return Color.alphaBlend(
    _kQuizCorrectTint.withValues(alpha: 0.22),
    scheme.surfaceContainerHighest,
  );
}

Color _quizWrongFill(ColorScheme scheme) {
  return Color.alphaBlend(
    Colors.red.withValues(alpha: 0.22),
    scheme.surfaceContainerHighest,
  );
}

Color _quizSelectedFill(ColorScheme scheme) {
  return Color.alphaBlend(
    _kQuizSelectGold.withValues(alpha: 0.48),
    scheme.surfaceContainerHighest,
  );
}

/// One sampled quiz item: mcq, match, order, or close. Continue stays with the pager.
class GrammarArticleQuizPage extends StatefulWidget {
  const GrammarArticleQuizPage({
    super.key,
    required this.question,
    required this.alreadySolved,
    required this.onSolved,
    required this.bottomClearance,
    this.articleTitle = '',
    this.cefr = '',
  });

  final GrammarArticleQuizQuestion question;
  final bool alreadySolved;
  final ValueChanged<bool> onSolved;
  final double bottomClearance;
  final String articleTitle;
  final String cefr;

  /// Test seam so MCQ order assertions stay deterministic.
  @visibleForTesting
  static Random Function() debugRandom = Random.new;

  @override
  State<GrammarArticleQuizPage> createState() => _GrammarArticleQuizPageState();
}

class _GrammarArticleQuizPageState extends State<GrammarArticleQuizPage> {
  late bool _solved;
  String? _selectedChoiceId;
  String? _wrongChoiceId;
  String? _selectedLeft;
  String? _selectedRight;
  String? _wrongLeft;
  String? _wrongRight;
  late List<GrammarArticleQuizChoice> _choices;
  late List<GrammarArticleQuizPair> _pairs;
  late List<String> _rightOptions;
  final Set<String> _matchedLefts = {};
  late List<String> _bank;
  final List<String> _built = [];
  final TextEditingController _closeController = TextEditingController();
  bool _closeWrong = false;
  late bool _liked;
  late bool _disliked;

  @override
  void initState() {
    super.initState();
    _bindQuestion();
  }

  @override
  void dispose() {
    _closeController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant GrammarArticleQuizPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Page shells can reuse this State when ids collide (or the parent
    // updates in place). Always rebind when the question instance changes.
    if (!identical(oldWidget.question, widget.question) ||
        oldWidget.question.id != widget.question.id) {
      _bindQuestion();
    } else if (widget.alreadySolved && !_solved) {
      _solved = true;
      _markAlreadySolvedVisuals();
    }
  }

  void _bindQuestion() {
    _solved = widget.alreadySolved;
    _selectedChoiceId = null;
    _wrongChoiceId = null;
    _selectedLeft = null;
    _selectedRight = null;
    _wrongLeft = null;
    _wrongRight = null;
    final rng = GrammarArticleQuizPage.debugRandom();
    // LLM payloads often put the correct MCQ first; shuffle so position is not a cue.
    _choices = List<GrammarArticleQuizChoice>.from(widget.question.choices)
      ..shuffle(rng);
    _pairs = List<GrammarArticleQuizPair>.from(widget.question.pairs);
    _rightOptions = [for (final pair in _pairs) pair.right]..shuffle(rng);
    _matchedLefts.clear();
    _bank = List<String>.from(widget.question.tokens)..shuffle(rng);
    _built.clear();
    _closeWrong = false;
    _closeController.text = '';
    _liked = widget.question.liked;
    _disliked = widget.question.disliked;
    _markAlreadySolvedVisuals();
  }

  void _markAlreadySolvedVisuals() {
    if (!_solved) return;
    if (widget.question.type == GrammarArticleQuizType.match) {
      _matchedLefts
        ..clear()
        ..addAll(_pairs.map((p) => p.left));
    }
    if (widget.question.type == GrammarArticleQuizType.order) {
      _built
        ..clear()
        ..addAll(widget.question.correctTokens);
      _bank.clear();
    }
    if (widget.question.type == GrammarArticleQuizType.close) {
      _closeWrong = false;
      _closeController.text = widget.question.correctAnswer;
    }
  }

  void _onFeedback({required bool liked}) {
    if (!_solved) return;
    final nextLiked = liked;
    final nextDisliked = !liked;
    if (_liked == nextLiked && _disliked == nextDisliked) return;
    setState(() {
      _liked = nextLiked;
      _disliked = nextDisliked;
    });
    unawaited(
      GrammarCatalogService.setQuestionFeedback(
        grammarQuestionId: widget.question.id,
        liked: nextLiked,
        disliked: nextDisliked,
      ),
    );
  }

  void _recordAttempt(bool succeeded) {
    unawaited(
      GrammarCatalogService.recordQuestionAnswer(
        grammarQuestionId: widget.question.id,
        succeeded: succeeded,
      ),
    );
  }

  void _markSolved() {
    if (_solved) return;
    setState(() => _solved = true);
    _recordAttempt(true);
    widget.onSolved(true);
  }

  void _onMcqTap(String id) {
    if (_solved) return;
    if (id == widget.question.correctId) {
      setState(() {
        _selectedChoiceId = id;
        _wrongChoiceId = null;
      });
      _markSolved();
      return;
    }
    setState(() {
      _selectedChoiceId = id;
      _wrongChoiceId = id;
    });
    _recordAttempt(false);
  }

  bool _isRightMatched(String right) {
    return _pairs.any(
      (p) => _matchedLefts.contains(p.left) && p.right == right,
    );
  }

  void _onMatchLeft(String left) => _onMatchCell(fromLeft: true, value: left);

  void _onMatchRight(String right) =>
      _onMatchCell(fromLeft: false, value: right);

  void _onMatchCell({required bool fromLeft, required String value}) {
    if (_solved) return;
    if (fromLeft && _matchedLefts.contains(value)) return;
    if (!fromLeft && _isRightMatched(value)) return;

    final tappingPending =
        fromLeft ? _selectedLeft == value : _selectedRight == value;
    if (tappingPending) {
      setState(() {
        _selectedLeft = null;
        _selectedRight = null;
        _wrongLeft = null;
        _wrongRight = null;
      });
      return;
    }

    final pendingOther = fromLeft ? _selectedRight : _selectedLeft;
    if (pendingOther != null) {
      final left = fromLeft ? value : pendingOther;
      final right = fromLeft ? pendingOther : value;
      _tryMatch(left: left, right: right);
      return;
    }

    setState(() {
      _wrongLeft = null;
      _wrongRight = null;
      if (fromLeft) {
        _selectedLeft = value;
        _selectedRight = null;
      } else {
        _selectedRight = value;
        _selectedLeft = null;
      }
    });
  }

  void _tryMatch({required String left, required String right}) {
    final ok = _pairs.any((p) => p.left == left && p.right == right);
    if (!ok) {
      setState(() {
        _selectedLeft = null;
        _selectedRight = null;
        _wrongLeft = left;
        _wrongRight = right;
      });
      _recordAttempt(false);
      return;
    }
    setState(() {
      _matchedLefts.add(left);
      _selectedLeft = null;
      _selectedRight = null;
      _wrongLeft = null;
      _wrongRight = null;
    });
    if (_matchedLefts.length == _pairs.length) {
      _markSolved();
    }
  }

  void _onOrderBankTap(String token) {
    if (_solved) return;
    setState(() {
      _bank.remove(token);
      _built.add(token);
    });
    _maybeCheckOrder();
  }

  void _onOrderBuiltTap(int index) {
    if (_solved) return;
    setState(() {
      _bank.add(_built.removeAt(index));
    });
  }

  void _maybeCheckOrder() {
    if (_built.length != widget.question.correctTokens.length) return;
    final ok =
        _built.join('\u0000') == widget.question.correctTokens.join('\u0000');
    if (ok) {
      _markSolved();
      return;
    }
    setState(() {
      _bank
        ..addAll(_built)
        ..shuffle();
      _built.clear();
    });
    _recordAttempt(false);
  }

  void _onCloseSubmit(String value) {
    if (_solved) return;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    if (isClozeWordCorrect(trimmed, widget.question.correctAnswer)) {
      setState(() => _closeWrong = false);
      _markSolved();
      return;
    }
    setState(() => _closeWrong = true);
    _recordAttempt(false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fromQuestion = widget.question.articleTitle.trim();
    final articleTitle =
        fromQuestion.isNotEmpty ? fromQuestion : widget.articleTitle.trim();
    final cefr = widget.question.cefr.trim().isNotEmpty
        ? widget.question.cefr.trim()
        : widget.cefr.trim();
    final cardFill = cefr.isEmpty
        ? scheme.surface
        : Color.alphaBlend(
            grammarCatalogCefrPastelBg(cefr, scheme).withValues(alpha: 0.32),
            scheme.surface,
          );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 14, 16, widget.bottomClearance),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            key: const ValueKey<String>('grammar-article-quiz-prompt-card'),
            color: cardFill,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (articleTitle.isNotEmpty) ...[
                    Text(
                      articleTitle,
                      key: const ValueKey<String>(
                        'grammar-article-quiz-article-title',
                      ),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface.withValues(alpha: 0.42),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Center(
                    child: _QuizMarkdown(
                      widget.question.prompt,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          switch (widget.question.type) {
            GrammarArticleQuizType.mcq => _McqBody(
                choices: _choices,
                selectedId: _selectedChoiceId,
                wrongId: _wrongChoiceId,
                solved: _solved,
                correctId: widget.question.correctId,
                onTap: _onMcqTap,
              ),
            GrammarArticleQuizType.match => _MatchBody(
                pairs: _pairs,
                rightOptions: _rightOptions,
                selectedLeft: _selectedLeft,
                selectedRight: _selectedRight,
                wrongLeft: _wrongLeft,
                wrongRight: _wrongRight,
                matchedLefts: _matchedLefts,
                hint: l10n.grammarArticleQuizMatchHint,
                onLeft: _onMatchLeft,
                onRight: _onMatchRight,
              ),
            GrammarArticleQuizType.order => _OrderBody(
                bank: _bank,
                built: _built,
                hint: l10n.grammarArticleQuizOrderHint,
                onBankTap: _onOrderBankTap,
                onBuiltTap: _onOrderBuiltTap,
              ),
            GrammarArticleQuizType.close => _CloseBody(
                sentence: widget.question.sentence,
                controller: _closeController,
                solved: _solved,
                wrong: _closeWrong,
                onSubmitted: _onCloseSubmit,
              ),
          },
          if (_solved) ...[
            if (widget.question.explain.isNotEmpty) ...[
              const SizedBox(height: 16),
              Center(
                child: _QuizMarkdown(
                  widget.question.explain,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            _QuestionFeedbackRow(
              liked: _liked,
              disliked: _disliked,
              likeTooltip: l10n.grammarArticleQuizLike,
              dislikeTooltip: l10n.grammarArticleQuizDislike,
              onLike: () => _onFeedback(liked: true),
              onDislike: () => _onFeedback(liked: false),
            ),
          ],
        ],
      ),
    );
  }
}

class _McqBody extends StatelessWidget {
  const _McqBody({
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
                    child: _QuizMarkdown(choice.text),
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
      return _quizCorrectFill(scheme);
    }
    if (wrongId == id) {
      return _quizWrongFill(scheme);
    }
    if (selectedId == id) {
      return scheme.secondaryContainer;
    }
    return scheme.surfaceContainerHighest;
  }
}

class _MatchBody extends StatelessWidget {
  const _MatchBody({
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
      _MatchChipState.done => _quizCorrectFill(scheme),
      _MatchChipState.wrong => _quizWrongFill(scheme),
      _MatchChipState.selected => _quizSelectedFill(scheme),
      _MatchChipState.idle => scheme.surfaceContainerHighest,
    };
    final border = switch (state) {
      _MatchChipState.selected => const BorderSide(
          color: _kQuizSelectGold,
          width: 1.8,
        ),
      _MatchChipState.wrong => const BorderSide(color: Colors.red, width: 1.4),
      _MatchChipState.done => BorderSide(
          color: _kQuizCorrectTint.withValues(alpha: 0.7),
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
              child: _QuizMarkdown(label),
            ),
          ),
        ),
      ),
    );
  }
}

enum _MatchChipState { idle, selected, wrong, done }

class _OrderBody extends StatelessWidget {
  const _OrderBody({
    required this.bank,
    required this.built,
    required this.hint,
    required this.onBankTap,
    required this.onBuiltTap,
  });

  final List<String> bank;
  final List<String> built;
  final String hint;
  final ValueChanged<String> onBankTap;
  final ValueChanged<int> onBuiltTap;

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
            for (var i = 0; i < built.length; i++)
              ActionChip(
                label: _QuizMarkdown(built[i]),
                onPressed: () => onBuiltTap(i),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final token in bank)
              ActionChip(
                label: _QuizMarkdown(token),
                onPressed: () => onBankTap(token),
              ),
          ],
        ),
      ],
    );
  }
}

class _CloseBody extends StatelessWidget {
  const _CloseBody({
    required this.sentence,
    required this.controller,
    required this.solved,
    required this.wrong,
    required this.onSubmitted,
  });

  static const _blank = '___';

  final String sentence;
  final TextEditingController controller;
  final bool solved;
  final bool wrong;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.titleMedium;
    final blankAt = sentence.indexOf(_blank);
    final before = blankAt < 0 ? sentence : sentence.substring(0, blankAt);
    final after =
        blankAt < 0 ? '' : sentence.substring(blankAt + _blank.length);
    return Material(
      color: solved
          ? _quizCorrectFill(scheme)
          : wrong
              ? _quizWrongFill(scheme)
              : scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 8,
          children: [
            if (before.trim().isNotEmpty)
              Text(before.trim(), style: style, textAlign: TextAlign.center),
            IntrinsicWidth(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 72, maxWidth: 200),
                child: TextField(
                  key: const ValueKey<String>(
                    'grammar-article-quiz-close-input',
                  ),
                  controller: controller,
                  enabled: !solved,
                  textAlign: TextAlign.center,
                  textInputAction: TextInputAction.done,
                  style: style,
                  onSubmitted: onSubmitted,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    suffixIcon: solved
                        ? null
                        : IconButton(
                            key: const ValueKey<String>(
                              'grammar-article-quiz-close-submit',
                            ),
                            tooltip:
                                MaterialLocalizations.of(context).okButtonLabel,
                            icon: const Icon(Icons.check),
                            onPressed: () => onSubmitted(controller.text),
                          ),
                  ),
                ),
              ),
            ),
            if (after.trim().isNotEmpty)
              Text(after.trim(), style: style, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _QuestionFeedbackRow extends StatelessWidget {
  const _QuestionFeedbackRow({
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

class _QuizMarkdown extends StatelessWidget {
  const _QuizMarkdown(this.data, {this.style});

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
