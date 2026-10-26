import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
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

    test('empty cached review workout cannot start a lesson', () {
      controller.debugSeedWorkoutCacheForTest(
        cardMode: 'learned',
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        exercises: const [],
      );

      expect(
        controller.canStartLessonFromCurrentWorkout(
          cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
          cardMode: 'learned',
        ),
        isFalse,
      );
      expect(controller.startLesson(), isFalse);
      expect(controller.isLessonActive, isFalse);
    });

    test('preferCached skips empty review cache so start can refetch due cards',
        () async {
      controller.debugSeedWorkoutCacheForTest(
        cardMode: 'learned',
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        exercises: const [],
      );

      await controller.generateWorkout(
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        cardMode: 'learned',
        preferCached: true,
      );

      // Empty cache is a miss; without a logged-in user the fetch reports
      // the language error instead of silently keeping the empty workout.
      expect(
        controller.errorMessage,
        contains('learning language'),
      );
      expect(controller.startLesson(), isFalse);
    });

    test('preferCached uses non-empty review cache without fetching', () async {
      controller.debugSeedWorkoutCacheForTest(
        cardMode: 'learned',
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        exercises: [sampleExercise(id: 1)],
      );

      await controller.generateWorkout(
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        cardMode: 'learned',
        preferCached: true,
      );

      expect(controller.errorMessage, isNull);
      expect(controller.exercises, isNotEmpty);
      expect(controller.startLesson(), isTrue);
      expect(controller.isLessonActive, isTrue);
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

    test(
        'invalidateAllWorkouts clears cache so lesson cannot start from stale data',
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

    test('clearDisplayed keeps an in-progress lesson and its cards', () {
      controller.debugSeedDisplayedWorkoutForTest(
        exercises: [sampleExercise(id: 7)],
      );
      expect(controller.startLesson(), isTrue);

      controller.invalidateWorkoutsForModes(
        const ['learned', 'new', 'practice'],
        clearDisplayed: true,
      );

      expect(controller.isLessonActive, isTrue);
      expect(controller.currentLessonIndex, 0);
      expect(controller.exercises, isNotEmpty);
      expect(controller.exercises.single.concept['id'], 7);
      expect(
        controller.canStartLessonFromCurrentWorkout(
          cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
          cardMode: 'learned',
        ),
        isFalse,
      );
      expect(controller.exercises.single.concept['id'], 7);
      expect(controller.isLessonActive, isTrue);
    });

    test('clearDisplayed still clears the hub when no lesson is active', () {
      controller.debugSeedWorkoutCacheForTest(
        cardMode: 'learned',
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        exercises: [sampleExercise(id: 7)],
      );

      controller.invalidateWorkoutsForModes(
        const ['learned'],
        clearDisplayed: true,
      );

      expect(controller.isLessonActive, isFalse);
      expect(controller.exercises, isEmpty);
      expect(
        controller.canStartLessonFromCurrentWorkout(
          cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
          cardMode: 'learned',
        ),
        isFalse,
      );
    });

    test('clearDisplayedStateForLanguageSwitch clears exercises and counts',
        () {
      controller.debugSeedDisplayedWorkoutForTest(
        exercises: [sampleExercise(id: 1)],
      );
      controller.debugSeedWorkoutCacheForTest(
        cardMode: 'learned',
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        exercises: [sampleExercise(id: 1)],
      );

      controller.clearDisplayedStateForLanguageSwitch();

      expect(controller.exercises, isEmpty);
      expect(controller.totalConceptsCount, 0);
      expect(controller.filteredConceptsCount, 0);
      expect(
        controller.canStartLessonFromCurrentWorkout(
          cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
          cardMode: 'learned',
        ),
        isFalse,
      );
    });
  });
}
