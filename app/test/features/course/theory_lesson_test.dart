import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/domain/theory_lesson.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:flutter_test/flutter_test.dart';

import 'theory_card_fixtures.dart';

/// Card [id] with the fixtures' mcq question, or a question this app cannot play.
TheoryCard _card(int id, {bool playable = true}) => TheoryCard.fromJson({
      ...ruleFirstJson(),
      'id': id,
      'question': playable ? mcqQuestionJson() : {'id': 9, 'type': 'drawing', 'payload': {}},
    });

void main() {
  group('theoryLessonExercises', () {
    test('new cards: every discovery first, then every question, in board order', () {
      final exercises = theoryLessonExercises([_card(1), _card(2), _card(3)], discover: true);
      expect([for (final e in exercises) (e.type, e.theoryCard!.id)], [
        (ExerciseType.theoryDiscovery, 1),
        (ExerciseType.theoryDiscovery, 2),
        (ExerciseType.theoryDiscovery, 3),
        (ExerciseType.theoryQuestion, 1),
        (ExerciseType.theoryQuestion, 2),
        (ExerciseType.theoryQuestion, 3),
      ]);
      expect({for (final e in exercises) e.id}, hasLength(6));
      expect(exercises.every((e) => e.isTheory && e.concept.isEmpty), isTrue);
    });

    test('review and practice: the questions only', () {
      final exercises = theoryLessonExercises([_card(1), _card(2)], discover: false);
      expect([for (final e in exercises) e.type], [ExerciseType.theoryQuestion, ExerciseType.theoryQuestion]);
    });

    test('a card whose question cannot be played keeps its discovery, loses its question', () {
      final cards = [_card(1), _card(2, playable: false), ruleFirstCard(question: false)];
      expect(cards[1].question, isNull);
      final discover = theoryLessonExercises(cards, discover: true);
      expect([for (final e in discover) (e.type, e.theoryCard!.id)], [
        (ExerciseType.theoryDiscovery, 1),
        (ExerciseType.theoryDiscovery, 2),
        (ExerciseType.theoryDiscovery, 11),
        (ExerciseType.theoryQuestion, 1),
      ]);
      expect(theoryLessonExercises(cards.sublist(1), discover: false), isEmpty);
    });

    test('a card listed twice counts once', () {
      expect(theoryLessonExercises([_card(1), _card(1)], discover: true), hasLength(2));
    });
  });

  test('theory types never come from the API: they fall back to discovery', () {
    for (final type in ['theory_discovery', 'theory_question']) {
      final exercise = Exercise.fromJson({'id': 'x', 'type': type, 'concept': <String, dynamic>{}});
      expect(exercise.type, ExerciseType.discovery);
      expect(exercise.isTheory, isFalse);
    }
    expect(ExerciseType.theoryDiscovery.apiValue, 'theory_discovery');
    expect(ExerciseType.theoryQuestion.apiValue, 'theory_question');
  });

  test('copyWith keeps the theory card', () {
    final exercise = Exercise.theory(_card(1), question: true).copyWith(concept: {'a': 1});
    expect(exercise.theoryCard?.id, 1);
  });

  group('theoryQuestionOutcome', () {
    test('right at once is a success; right after looking at the rule is a hint', () {
      expect(theoryQuestionOutcome(TheoryResult.success, lookedAtRule: false), ExerciseOutcome.succeeded);
      expect(theoryQuestionOutcome(TheoryResult.success, lookedAtRule: true), ExerciseOutcome.neededHints);
      expect(theoryQuestionOutcome(TheoryResult.hint, lookedAtRule: false), ExerciseOutcome.neededHints);
    });

    test('wrong stays wrong, rule or not', () {
      expect(theoryQuestionOutcome(TheoryResult.fail, lookedAtRule: false), ExerciseOutcome.failed);
      expect(theoryQuestionOutcome(TheoryResult.fail, lookedAtRule: true), ExerciseOutcome.failed);
    });
  });

  group('theoryAnswerFor', () {
    final start = DateTime.utc(2026, 12, 16, 9);
    final end = DateTime.utc(2026, 12, 16, 9, 1);

    test('a discovery is a success with its time on screen and no question', () {
      final answer = theoryAnswerFor(Exercise.theory(_card(4), question: false), ExerciseOutcome.succeeded,
          start: start, end: end)!;
      expect(answer.toJson(), {
        'theory_card_id': 4,
        'theory_question_id': null,
        'exercise_type': 'theory_discovery',
        'result': 'success',
        'start_time': '2026-12-16T09:00:00.000Z',
        'end_time': '2026-12-16T09:01:00.000Z',
      });
    });

    test('a question carries its id and its result', () {
      final exercise = Exercise.theory(_card(4), question: true);
      for (final (outcome, result) in [
        (ExerciseOutcome.succeeded, 'success'),
        (ExerciseOutcome.neededHints, 'hint'),
        (ExerciseOutcome.failed, 'fail'),
      ]) {
        final json = theoryAnswerFor(exercise, outcome, start: start, end: end)!.toJson();
        expect(json['exercise_type'], 'theory_question');
        expect(json['theory_question_id'], 31);
        expect(json['result'], result);
      }
    });

    test('a word exercise has no theory answer', () {
      const word = Exercise(id: 'w', type: ExerciseType.matchInfoImage, concept: {'id': 1});
      expect(theoryAnswerFor(word, ExerciseOutcome.succeeded, start: start, end: end), isNull);
    });
  });
}
