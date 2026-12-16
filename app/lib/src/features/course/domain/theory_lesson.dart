import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';

/// The exercises of a lesson on theory [cards], in order: with [discover] (new cards) each card's
/// discovery, then each card's question; without it (review, practice) the questions only. A card
/// whose question this app cannot play ([TheoryCard.question] null) has no question exercise; a
/// card listed twice counts once.
List<Exercise> theoryLessonExercises(List<TheoryCard> cards, {required bool discover}) {
  final seen = <int>{};
  final unique = [for (final card in cards) if (seen.add(card.id)) card];
  return [
    if (discover)
      for (final card in unique) Exercise.theory(card, question: false),
    for (final card in unique)
      if (card.question != null) Exercise.theory(card, question: true),
  ];
}

/// A theory question's outcome: right after the learner turned the card to its rule first is a
/// hint, as is an answer [TheoryQuestionView] reports as hint; a wrong try or a reveal fails.
ExerciseOutcome theoryQuestionOutcome(TheoryResult result, {required bool lookedAtRule}) => switch (result) {
      TheoryResult.fail => ExerciseOutcome.failed,
      TheoryResult.hint => ExerciseOutcome.neededHints,
      TheoryResult.success => lookedAtRule ? ExerciseOutcome.neededHints : ExerciseOutcome.succeeded,
    };

/// The answer theory exercise [exercise] records for [outcome]; null for a word exercise. A
/// discovery is always a success: the card was seen.
TheoryAnswer? theoryAnswerFor(
  Exercise exercise,
  ExerciseOutcome outcome, {
  required DateTime start,
  required DateTime end,
}) {
  final card = exercise.theoryCard;
  if (card == null || !exercise.type.isTheory) return null;
  final question = exercise.type == ExerciseType.theoryQuestion;
  return TheoryAnswer(
    cardId: card.id,
    questionId: question ? card.question?.id : null,
    exerciseType: question ? TheoryExerciseType.question : TheoryExerciseType.discovery,
    result: !question
        ? TheoryResult.success
        : switch (outcome) {
            ExerciseOutcome.succeeded => TheoryResult.success,
            ExerciseOutcome.neededHints => TheoryResult.hint,
            ExerciseOutcome.failed => TheoryResult.fail,
          },
    startTime: start,
    endTime: end,
  );
}
