import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';

void main() {
  group('LearnController workout cache', () {
    late LearnController controller;

    setUp(() {
      controller = LearnController(
        AuthProvider(),
        lessonCompletionNotifier: LessonCompletionNotifier(),
      );
    });

    tearDown(() {
      controller.dispose();
    });

    Exercise sampleExercise({required int id}) {
      return Exercise(
        id: 'ex-$id',
        type: ExerciseType.discovery,
        concept: {'id': id},
      );
    }

    test('canStartLessonFromCurrentWorkout requires scoped cache entry', () {
      final exercises = [sampleExercise(id: 1)];
      controller.debugSeedDisplayedWorkoutForTest(exercises: exercises);

      expect(
        controller.canStartLessonFromCurrentWorkout(
          cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
          cardMode: 'learned',
        ),
        isFalse,
      );
    });

    test('canStartLessonFromCurrentWorkout true when cache matches filters',
        () {
      final exercises = [sampleExercise(id: 1)];
      controller.debugSeedWorkoutCacheForTest(
        cardMode: 'learned',
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        exercises: exercises,
      );

      expect(
        controller.canStartLessonFromCurrentWorkout(
          cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
          cardMode: 'learned',
        ),
        isTrue,
      );
    });

    test('batchUpdateFilters clears stale displayed workout', () {
      controller.debugSeedDisplayedWorkoutForTest(
        exercises: [sampleExercise(id: 1)],
      );

      controller.batchUpdateFilters(topicIds: {42});

      expect(controller.exercises, isEmpty);
      expect(
        controller.canStartLessonFromCurrentWorkout(
          cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
          cardMode: 'learned',
        ),
        isFalse,
      );
    });

    test('canStartLessonFromCurrentWorkout syncs displayed workout from cache',
        () {
      controller.debugSeedWorkoutCacheForTest(
        cardMode: 'learned',
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        exercises: [sampleExercise(id: 99)],
      );
      controller.debugSeedDisplayedWorkoutForTest(
        exercises: [sampleExercise(id: 1)],
      );

      expect(
        controller.canStartLessonFromCurrentWorkout(
          cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
          cardMode: 'learned',
        ),
        isTrue,
      );
      expect(controller.exercises.single.concept['id'], 99);
    });

    test('invalidateAllWorkouts clears cache so lesson cannot start from stale data',
        () {
      controller.debugSeedWorkoutCacheForTest(
        cardMode: 'learned',
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        exercises: [sampleExercise(id: 1)],
      );

      controller.invalidateAllWorkouts();

      expect(
        controller.canStartLessonFromCurrentWorkout(
          cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
          cardMode: 'learned',
        ),
        isFalse,
      );
    });

    test('clearing user-scoped state drops an active lesson and performance',
        () {
      final exercise = Exercise(
        id: 'interactive-1',
        type: ExerciseType.matchInfoImage,
        concept: {'id': 1},
      );
      controller.debugSeedDisplayedWorkoutForTest(exercises: [exercise]);
      controller.startLesson();
      controller.startExerciseTracking(exercise);
      controller.completeExerciseTracking(
        exercise,
        ExerciseOutcome.succeeded,
      );

      controller.debugClearUserScopedStateForTest();

      expect(controller.isLessonActive, isFalse);
      expect(controller.exercises, isEmpty);
      expect(controller.exercisePerformances, isEmpty);
    });
  });
}
