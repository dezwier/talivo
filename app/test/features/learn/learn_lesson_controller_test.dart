import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_lesson_controller.dart';

import '../../support/exercise_fixtures.dart';

void main() {
  group('LearnLessonController.waitForDbUpdate', () {
    test('returns immediately when no sync is in flight', () async {
      final controller = LearnLessonController();
      await controller.waitForDbUpdate().timeout(Duration.zero);
    });

    test('awaits the in-flight lesson sync future', () async {
      final controller = LearnLessonController();
      final delayed = Completer<void>();
      controller.setDbUpdateFuture(delayed.future);

      var completed = false;
      final wait = controller.waitForDbUpdate().then((_) => completed = true);

      await Future<void>.delayed(Duration.zero);
      expect(completed, isFalse);

      delayed.complete();
      await wait;
      expect(completed, isTrue);
    });
  });
  group('LearnLessonController answers', () {
    final exercise = Exercise(
      id: 'close-1',
      type: ExerciseType.closeExercise,
      concept: conceptFixture(id: 1, learningTerm: 'la casa'),
    );
    List<ExerciseOutcome> outcomes(LearnLessonController c) =>
        [for (final p in c.exercisePerformances) p.outcome];

    test('a failure stays when the exercise is passed after Previous', () {
      final controller = LearnLessonController();
      controller.startExerciseTracking(exercise);
      controller.completeExerciseTracking(exercise, ExerciseOutcome.failed);

      // Previous, then Next: the exercise is shown anew and passed.
      controller.startExerciseTracking(exercise);
      controller.completeExerciseTracking(exercise, ExerciseOutcome.succeeded);

      expect(outcomes(controller),
          [ExerciseOutcome.failed, ExerciseOutcome.succeeded]);
    });

    test('Mark as correct changes the answer of the same attempt', () {
      final controller = LearnLessonController();
      controller.startExerciseTracking(exercise);
      controller.completeExerciseTracking(exercise, ExerciseOutcome.failed);
      final answeredAt = controller.exercisePerformances.single.endTime;

      controller.completeExerciseTracking(exercise, ExerciseOutcome.succeeded);

      expect(outcomes(controller), [ExerciseOutcome.succeeded]);
      expect(controller.exercisePerformances.single.endTime, answeredAt);
    });
  });
}
