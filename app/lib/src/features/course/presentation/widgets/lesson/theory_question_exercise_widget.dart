import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_lesson.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_evaluation_bottom_actions.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_exercise_phase_layout.dart';

/// A theory card's question in a lesson: the card starts on its question and turns to its rule only
/// once it is answered ([TheoryFlipCard]). The outcome is reported once
/// ([onExerciseComplete]), then Next ([onComplete]) moves on.
class TheoryQuestionExerciseWidget extends StatefulWidget {
  const TheoryQuestionExerciseWidget({
    super.key,
    required this.exercise,
    required this.onComplete,
    this.onExerciseStart,
    this.onExerciseComplete,
    this.learningLanguage,
    this.streak = 0,
  });

  final Exercise exercise;

  /// First-try right answers in a row in the lesson before this question.
  final int streak;

  /// The lesson's learning language (the examples' speakers, [TheoryFlipCard.learningLanguage]).
  final String? learningLanguage;
  final VoidCallback onComplete;
  final void Function(Exercise exercise)? onExerciseStart;
  final void Function(Exercise exercise, ExerciseOutcome outcome,
      {int? hintCount, String? failureReason})? onExerciseComplete;

  static const nextKey = 'theory-question-next';

  @override
  State<TheoryQuestionExerciseWidget> createState() =>
      _TheoryQuestionExerciseWidgetState();
}

class _TheoryQuestionExerciseWidgetState
    extends State<TheoryQuestionExerciseWidget> {
  ExerciseOutcome? _outcome;
  TheoryResult? _result;

  @override
  void initState() {
    super.initState();
    widget.onExerciseStart?.call(widget.exercise);
  }

  void _onAnswered(TheoryResult result) {
    if (_outcome != null) return;
    final outcome = theoryQuestionOutcome(result);
    setState(() {
      _outcome = outcome;
      _result = result;
    });
    widget.onExerciseComplete?.call(widget.exercise, outcome);
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.exercise.theoryCard;
    if (card == null || card.question == null) return const SizedBox.shrink();
    final answered = _outcome != null;
    final streak = switch (_result) {
      null => widget.streak,
      TheoryResult.success => widget.streak + 1,
      TheoryResult.hint || TheoryResult.fail => 0,
    };
    return ClozeExercisePhaseLayout(
      showEvaluationOnly: answered,
      cardHorizontalPadding: 0,
      card: TheoryFlipCard(
        card: card,
        quiz: true,
        answered: answered,
        onAnswered: _onAnswered,
        outerPadding: kLessonDictionaryCardOuterPadding,
        learningLanguage: widget.learningLanguage,
        streak: streak,
      ),
      bottomActions: Padding(
        key: const ValueKey<String>(TheoryQuestionExerciseWidget.nextKey),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ExerciseEvaluationBottomActions(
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
