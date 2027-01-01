import 'dart:async' show unawaited;
import 'dart:math' show Random;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/domain/theory_question_payload.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_choice_bodies.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_close_body.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_header.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_motion.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_style.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/reading_help.dart';
import 'package:archipelago/src/features/learn/presentation/cloze_evaluation.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The back of a theory card: its one question (mcq, close, match or order).
///
/// A wrong try sounds wrong and may be tried again; the question is done when it is right or the
/// answer is revealed. [onAnswered] then gets the result once: [TheoryResult.success] right at
/// once, [TheoryResult.hint] right with a hint (close questions), [TheoryResult.fail] after a
/// wrong try or a reveal. Once done the question shows its explanation.
///
/// Under a [ReadingHelp] that is on, a fill-in answer may also be typed as it is read in Latin
/// letters (`wa` for `は`); it then shows in the reading's gap, and the hint spells the reading.
///
/// Above the question: its kind and, in a lesson, the [streak] of first-try right answers.
/// A right answer pops its tile with a gold burst, a wrong one shakes it; both with a haptic.
class TheoryQuestionView extends StatefulWidget {
  const TheoryQuestionView({
    super.key,
    required this.question,
    required this.onAnswered,
    this.answered = false,
    this.streak,
    this.closeActions,
  });

  /// Where a fill-in question's Reveal, Hint and Enter sit outside the card (a lesson); null keeps
  /// them under the sentence.
  final QuestionCloseActions? closeActions;

  /// First-try right answers in a row in the lesson, this one included once answered; null
  /// outside a lesson (no badge).
  final int? streak;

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
  static const explainCardKey = 'theory-question-explain-card';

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
  final QuestionTicks _ticks = QuestionTicks();

  QuestionPayload get _payload => widget.question.payload;

  @override
  void initState() {
    super.initState();
    _closeController.addListener(_syncCloseActions);
    _bindQuestion();
  }

  @override
  void dispose() {
    _closeController.removeListener(_syncCloseActions);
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
      _syncCloseActions();
    }
  }

  /// Tells [TheoryQuestionView.closeActions] whether a fill-in question waits and what its buttons
  /// do; during a build, after it.
  void _syncCloseActions() {
    final actions = widget.closeActions;
    if (actions == null || !mounted) return;
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _syncCloseActions());
      return;
    }
    actions.set(
      open: _payload is ClosePayload && !_solved,
      canSubmit: _closeController.text.trim().isNotEmpty,
      onReveal: _onCloseReveal,
      onHint: _onCloseHint,
      onEnter: () => _onCloseSubmit(_closeController.text),
    );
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
    _ticks.clear();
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
    _syncCloseActions();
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

  /// A wrong try: [tiles] shake.
  void _wrongTry(List<String> tiles) {
    _wrongTries++;
    setState(() {
      for (final tile in tiles) {
        _ticks.bumpShake(tile);
      }
    });
    unawaited(HapticFeedback.heavyImpact());
    unawaited(AnswerSounds.play(correct: false));
  }

  void _finish(TheoryResult result, {bool sound = true, List<String> tiles = const []}) {
    if (_solved) return;
    setState(() {
      _solved = true;
      for (final tile in tiles) {
        _ticks.bumpPop(tile);
      }
    });
    _syncCloseActions();
    if (sound) {
      unawaited(HapticFeedback.mediumImpact());
      unawaited(AnswerSounds.play(correct: true));
    }
    widget.onAnswered(result);
  }

  /// Solved: [tiles] pop.
  void _solve(List<String> tiles) {
    final result = _wrongTries > 0
        ? TheoryResult.fail
        : _hinted
            ? TheoryResult.hint
            : TheoryResult.success;
    _finish(result, tiles: tiles);
  }

  void _onMcqTap(String id) {
    final payload = _payload;
    if (_solved || payload is! McqPayload) return;
    final right = id == payload.correctId;
    setState(() {
      _selectedChoiceId = id;
      _wrongChoiceId = right ? null : id;
    });
    final tile = QuestionMcqBody.tileKey(id);
    right ? _solve([tile]) : _wrongTry([tile]);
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
    final tiles = [QuestionMatchBody.leftTile(left), QuestionMatchBody.rightTile(right)];
    if (!ok) {
      _wrongTry(tiles);
    } else if (_matchedLefts.length == _pairs.length) {
      _solve(tiles);
    } else {
      setState(() {
        for (final tile in tiles) {
          _ticks.bumpPop(tile);
        }
      });
      unawaited(HapticFeedback.lightImpact());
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
      _solve(const [QuestionOrderBody.tile]);
      return;
    }
    setState(() {
      _bank
        ..addAll(_built)
        ..shuffle();
      _built.clear();
    });
    _wrongTry(const [QuestionOrderBody.tile]);
  }

  void _onCloseSubmit(String value) {
    final payload = _payload;
    if (_solved || payload is! ClosePayload) return;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    // With the reading help on, the answer may be typed as it is read in Latin letters.
    final reading = ReadingHelp.peek(context, payload.correct);
    if (isClozeWordCorrect(trimmed, payload.correct) || (reading != null && isClozeWordCorrect(trimmed, reading))) {
      _closeFocusNode.unfocus();
      setState(() {
        _closeWrong = false;
        _closeController.text = payload.correct;
      });
      _solve(const [_closeTile]);
      return;
    }
    setState(() => _closeWrong = true);
    _wrongTry(const [_closeTile]);
  }

  static const _closeTile = 'close';

  void _onCloseHint() {
    final payload = _payload;
    if (_solved || payload is! ClosePayload) return;
    final current = _closeController.text;
    // A learner typing Latin letters is helped towards the reading, not the script.
    final reading = ReadingHelp.peek(context, payload.correct);
    final target = reading != null && ReadingHelp.isLatin(current) ? reading : payload.correct;
    final corrected = clozeHintReplaceFirstDifference(current, target);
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
        QuestionHeader(payload: _payload, streak: widget.streak),
        const SizedBox(height: 8),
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
              ticks: _ticks,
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
              ticks: _ticks,
            ),
          OrderPayload() => QuestionOrderBody(
              bank: _bank,
              built: _built,
              hint: l10n.questionOrderHint,
              onBankTap: _onOrderBankTap,
              onBuiltTap: _onOrderBuiltTap,
              ticks: _ticks,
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
              popTick: _ticks.pop(_closeTile),
              shakeTick: _ticks.shake(_closeTile),
              showActions: widget.closeActions == null,
            ),
        },
        if (_solved && question.explain.isNotEmpty) ...[
          const SizedBox(height: 16),
          DecoratedBox(
            key: const ValueKey<String>(TheoryQuestionView.explainCardKey),
            decoration: BoxDecoration(
              color: kQuestionSelectGold.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kQuestionSelectGold.withValues(alpha: 0.35)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(Icons.lightbulb_rounded, size: 20, color: kQuestionSelectGold),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: QuestionText(
                      question.explain,
                      key: const ValueKey<String>(TheoryQuestionView.explainKey),
                      textAlign: TextAlign.start,
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
