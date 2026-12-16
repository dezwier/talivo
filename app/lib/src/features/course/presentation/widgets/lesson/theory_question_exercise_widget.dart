import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_lesson.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_evaluation_bottom_actions.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_exercise_phase_layout.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// A theory card's question in a lesson: the card starts on its question; turning it to the rule
/// before answering is allowed and makes a right answer a hint. The outcome is reported once
/// ([onExerciseComplete]), then Next ([onComplete]) moves on. In a practice lesson ([onFinishLesson])
/// the Next's place offers "Finish lesson" until the question is answered, as word practice does.
class TheoryQuestionExerciseWidget extends StatefulWidget {
  const TheoryQuestionExerciseWidget({
    super.key,
    required this.exercise,
    required this.onComplete,
    this.onExerciseStart,
    this.onExerciseComplete,
    this.onFinishLesson,
    this.learningLanguage,
  });

  final Exercise exercise;

  /// The lesson's learning language (the examples' speakers, [TheoryFlipCard.learningLanguage]).
  final String? learningLanguage;
  final VoidCallback onComplete;
  final void Function(Exercise exercise)? onExerciseStart;
  final void Function(Exercise exercise, ExerciseOutcome outcome, {int? hintCount, String? failureReason})?
      onExerciseComplete;

  /// A practice lesson's early end.
  final VoidCallback? onFinishLesson;

  static const nextKey = 'theory-question-next';
  static const finishKey = 'theory-question-finish';

  @override
  State<TheoryQuestionExerciseWidget> createState() => _TheoryQuestionExerciseWidgetState();
}

class _TheoryQuestionExerciseWidgetState extends State<TheoryQuestionExerciseWidget> {
  bool _lookedAtRule = false;
  ExerciseOutcome? _outcome;

  @override
  void initState() {
    super.initState();
    widget.onExerciseStart?.call(widget.exercise);
  }

  void _onBackVisibleChanged(bool backVisible) {
    // Only before the answer: turning the card afterwards changes nothing.
    if (!backVisible && _outcome == null) _lookedAtRule = true;
  }

  void _onAnswered(TheoryResult result) {
    if (_outcome != null) return;
    final outcome = theoryQuestionOutcome(result, lookedAtRule: _lookedAtRule);
    setState(() => _outcome = outcome);
    widget.onExerciseComplete?.call(widget.exercise, outcome);
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.exercise.theoryCard;
    if (card == null || card.question == null) return const SizedBox.shrink();
    final answered = _outcome != null;
    final finish = widget.onFinishLesson;
    return ClozeExercisePhaseLayout(
      showEvaluationOnly: answered,
      cardHorizontalPadding: 0,
      card: TheoryFlipCard(
        card: card,
        quiz: true,
        answered: answered,
        onAnswered: _onAnswered,
        onBackVisibleChanged: _onBackVisibleChanged,
        outerPadding: kLessonDictionaryCardOuterPadding,
        learningLanguage: widget.learningLanguage,
      ),
      bottomActions: Padding(
        key: const ValueKey<String>(TheoryQuestionExerciseWidget.nextKey),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: !answered && finish != null
            ? ExerciseNextButton(
                key: const ValueKey<String>(TheoryQuestionExerciseWidget.finishKey),
                onPressed: finish,
                label: AppLocalizations.of(context)!.learnFinishLesson,
                icon: Icons.flag_rounded,
              )
            : ExerciseEvaluationBottomActions(
                showMarkAsCorrect: false,
                markAsCorrectVisible: false,
                markAsCorrectInteractive: false,
                nextVisible: answered,
                nextInteractive: answered,
                markAsCorrectSelected: false,
                onMarkAsCorrectPressed: () {},
                onNextPressed: widget.onComplete,
              ),
      ),
      // As before the answer, so the card keeps its height when Next appears.
      inputBottomPadding: 16,
    );
  }
}
