import 'dart:async' show unawaited;
import 'dart:math' show Random;

import 'package:flutter/material.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/domain/theory_question_payload.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_choice_bodies.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_close_body.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_style.dart';
import 'package:archipelago/src/features/learn/presentation/cloze_evaluation.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The back of a theory card: its one question (mcq, close, match or order).
///
/// A wrong try sounds wrong and may be tried again; the question is done when it is right or the
/// answer is revealed. [onAnswered] then gets the result once: [TheoryResult.success] right at
/// once, [TheoryResult.hint] right with a hint (close questions), [TheoryResult.fail] after a
/// wrong try or a reveal. Once done the question shows its explanation.
class TheoryQuestionView extends StatefulWidget {
  const TheoryQuestionView({
    super.key,
    required this.question,
    required this.onAnswered,
    this.answered = false,
  });

  final TheoryQuestion question;
  final ValueChanged<TheoryResult> onAnswered;

  /// Show the question as done already (its answer and explanation).
  final bool answered;

  static String choiceKey(String id) => QuestionMcqBody.choiceKey(id);
  static const closeInputKey = QuestionCloseBody.inputKey;
  static const closeHintKey = QuestionCloseBody.hintKey;
  static const closeRevealKey = QuestionCloseBody.revealKey;
  static const closeSubmitKey = QuestionCloseBody.submitKey;
  static const promptKey = 'theory-question-prompt';
  static const explainKey = 'theory-question-explain';

  /// Test seam so the order of choices stays deterministic.
  @visibleForTesting
  static Random Function() debugRandom = Random.new;

  @override
  State<TheoryQuestionView> createState() => _TheoryQuestionViewState();
}

class _TheoryQuestionViewState extends State<TheoryQuestionView> {
  late bool _solved;
  int _wrongTries = 0;
  bool _hinted = false;
  String? _selectedChoiceId;
  String? _wrongChoiceId;
  String? _selectedLeft;
  String? _selectedRight;
  String? _wrongLeft;
  String? _wrongRight;
  List<QuestionChoice> _choices = const [];
  List<QuestionPair> _pairs = const [];
  List<String> _rightOptions = const [];
  final Set<String> _matchedLefts = {};
  List<QuestionOrderPiece> _bank = [];
  final List<QuestionOrderPiece> _built = [];
  final TextEditingController _closeController = TextEditingController();
  final FocusNode _closeFocusNode = FocusNode();
  bool _closeWrong = false;

  QuestionPayload get _payload => widget.question.payload;

  @override
  void initState() {
    super.initState();
    _bindQuestion();
  }

  @override
  void dispose() {
    _closeController.dispose();
    _closeFocusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TheoryQuestionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.question, widget.question) || oldWidget.question.id != widget.question.id) {
      _bindQuestion();
    } else if (widget.answered && !_solved) {
      _solved = true;
      _showSolved();
    }
  }

  void _bindQuestion() {
    _solved = widget.answered;
    _wrongTries = 0;
    _hinted = false;
    _selectedChoiceId = null;
    _wrongChoiceId = null;
    _selectedLeft = null;
    _selectedRight = null;
    _wrongLeft = null;
    _wrongRight = null;
    _matchedLefts.clear();
    _built.clear();
    _closeWrong = false;
    _closeController.text = '';
    final rng = TheoryQuestionView.debugRandom();
    final payload = _payload;
    // Generated payloads often put the right choice first: shuffle so position is not a cue.
    _choices = payload is McqPayload ? (List.of(payload.choices)..shuffle(rng)) : const [];
    _pairs = payload is MatchPayload ? List.of(payload.pairs) : const [];
    _rightOptions = [for (final pair in _pairs) pair.right]..shuffle(rng);
    final tokens = payload is OrderPayload ? (List.of(payload.tokens)..shuffle(rng)) : const <String>[];
    _bank = [for (var i = 0; i < tokens.length; i++) QuestionOrderPiece(i, tokens[i])];
    _showSolved();
    _requestCloseFocus();
  }

  void _requestCloseFocus() {
    if (_payload is! ClosePayload || _solved) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _solved || _payload is! ClosePayload) return;
      _closeFocusNode.requestFocus();
    });
  }

  void _showSolved() {
    if (!_solved) return;
    final payload = _payload;
    switch (payload) {
      case MatchPayload():
        _matchedLefts
          ..clear()
          ..addAll(_pairs.map((p) => p.left));
      case OrderPayload():
        _built
          ..clear()
          ..addAll([for (var i = 0; i < payload.correct.length; i++) QuestionOrderPiece(i, payload.correct[i])]);
        _bank.clear();
      case ClosePayload():
        _closeWrong = false;
        _closeController.text = payload.correct;
      case McqPayload():
        break;
    }
  }

  void _wrongTry() {
    _wrongTries++;
    unawaited(AnswerSounds.play(correct: false));
  }

  void _finish(TheoryResult result, {bool sound = true}) {
    if (_solved) return;
    setState(() => _solved = true);
    if (sound) unawaited(AnswerSounds.play(correct: true));
    widget.onAnswered(result);
  }

  void _solve() {
    final result = _wrongTries > 0
        ? TheoryResult.fail
        : _hinted
            ? TheoryResult.hint
            : TheoryResult.success;
    _finish(result);
  }

  void _onMcqTap(String id) {
    final payload = _payload;
    if (_solved || payload is! McqPayload) return;
    final right = id == payload.correctId;
    setState(() {
      _selectedChoiceId = id;
      _wrongChoiceId = right ? null : id;
    });
    right ? _solve() : _wrongTry();
  }

  bool _isRightMatched(String right) => _pairs.any((p) => _matchedLefts.contains(p.left) && p.right == right);

  void _onMatchCell({required bool fromLeft, required String value}) {
    if (_solved) return;
    if (fromLeft && _matchedLefts.contains(value)) return;
    if (!fromLeft && _isRightMatched(value)) return;
    final tappingPending = fromLeft ? _selectedLeft == value : _selectedRight == value;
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
      _tryMatch(left: fromLeft ? value : pendingOther, right: fromLeft ? pendingOther : value);
      return;
    }
    setState(() {
      _wrongLeft = null;
      _wrongRight = null;
      _selectedLeft = fromLeft ? value : null;
      _selectedRight = fromLeft ? null : value;
    });
  }

  void _tryMatch({required String left, required String right}) {
    final ok = _pairs.any((p) => p.left == left && p.right == right);
    setState(() {
      _selectedLeft = null;
      _selectedRight = null;
      _wrongLeft = ok ? null : left;
      _wrongRight = ok ? null : right;
      if (ok) _matchedLefts.add(left);
    });
    if (!ok) {
      _wrongTry();
    } else if (_matchedLefts.length == _pairs.length) {
      _solve();
    }
  }

  void _onOrderBankTap(int index) {
    if (_solved || index < 0 || index >= _bank.length) return;
    setState(() => _built.add(_bank.removeAt(index)));
    _maybeCheckOrder();
  }

  void _onOrderBuiltTap(int index) {
    if (_solved || index < 0 || index >= _built.length) return;
    setState(() => _bank.add(_built.removeAt(index)));
  }

  void _maybeCheckOrder() {
    final payload = _payload;
    if (payload is! OrderPayload || _built.length != payload.correct.length) return;
    if (_built.map((p) => p.text).join('\u0000') == payload.correct.join('\u0000')) {
      _solve();
      return;
    }
    setState(() {
      _bank
        ..addAll(_built)
        ..shuffle();
      _built.clear();
    });
    _wrongTry();
  }

  void _onCloseSubmit(String value) {
    final payload = _payload;
    if (_solved || payload is! ClosePayload) return;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    if (isClozeWordCorrect(trimmed, payload.correct)) {
      _closeFocusNode.unfocus();
      setState(() {
        _closeWrong = false;
        _closeController.text = payload.correct;
      });
      _solve();
      return;
    }
    setState(() => _closeWrong = true);
    _wrongTry();
  }

  void _onCloseHint() {
    final payload = _payload;
    if (_solved || payload is! ClosePayload) return;
    final current = _closeController.text;
    final corrected = clozeHintReplaceFirstDifference(current, payload.correct);
    if (corrected == current) return;
    _hinted = true;
    _closeController.value = TextEditingValue(
      text: corrected,
      selection: TextSelection.collapsed(offset: corrected.length),
    );
    setState(() => _closeWrong = false);
    _closeFocusNode.requestFocus();
  }

  void _onCloseReveal() {
    final payload = _payload;
    if (_solved || payload is! ClosePayload) return;
    _closeFocusNode.unfocus();
    setState(() {
      _closeController.text = payload.correct;
      _closeWrong = true;
    });
    _finish(TheoryResult.fail, sound: false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final question = widget.question;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (question.prompt.isNotEmpty) ...[
          Material(
            key: const ValueKey<String>(TheoryQuestionView.promptKey),
            color: scheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Center(child: QuestionText(question.prompt, style: theme.textTheme.titleMedium)),
            ),
          ),
          const SizedBox(height: 16),
        ],
        switch (_payload) {
          McqPayload(:final correctId) => QuestionMcqBody(
              choices: _choices,
              selectedId: _selectedChoiceId,
              wrongId: _wrongChoiceId,
              solved: _solved,
              correctId: correctId,
              onTap: _onMcqTap,
            ),
          MatchPayload() => QuestionMatchBody(
              pairs: _pairs,
              rightOptions: _rightOptions,
              selectedLeft: _selectedLeft,
              selectedRight: _selectedRight,
              wrongLeft: _wrongLeft,
              wrongRight: _wrongRight,
              matchedLefts: _matchedLefts,
              hint: l10n.questionMatchHint,
              onLeft: (left) => _onMatchCell(fromLeft: true, value: left),
              onRight: (right) => _onMatchCell(fromLeft: false, value: right),
            ),
          OrderPayload() => QuestionOrderBody(
              bank: _bank,
              built: _built,
              hint: l10n.questionOrderHint,
              onBankTap: _onOrderBankTap,
              onBuiltTap: _onOrderBuiltTap,
            ),
          ClosePayload(:final sentence, :final correct) => QuestionCloseBody(
              sentence: sentence,
              correctAnswer: correct,
              controller: _closeController,
              focusNode: _closeFocusNode,
              solved: _solved,
              wrong: _closeWrong,
              onSubmitted: _onCloseSubmit,
              onHint: _onCloseHint,
              onReveal: _onCloseReveal,
            ),
        },
        if (_solved && question.explain.isNotEmpty) ...[
          const SizedBox(height: 16),
          QuestionText(
            question.explain,
            key: const ValueKey<String>(TheoryQuestionView.explainKey),
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}
