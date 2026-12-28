import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';

import '../course/course_fakes.dart' show mockAudioPlayerChannels;

void main() {
  group('LearnController workout cache', () {
    late LearnController controller;

    setUp(() {
      controller = LearnController(
        AuthProvider(),
        kind: CardKind.words,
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

    test(
        'preferCached skips empty review cache so start can refetch due cards',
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

      final applied = await controller.generateWorkout(
        cardsToLearn: LessonScenarioRegistry.reviewCards.cardsToLearn,
        cardMode: 'learned',
        preferCached: true,
      );

      expect(applied, isTrue);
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

    test('a filter change during a lesson leaves the lesson alone', () {
      final exercises = [sampleExercise(id: 1), sampleExercise(id: 2)];
      controller.debugSeedDisplayedWorkoutForTest(exercises: exercises);
      expect(controller.startLesson(), isTrue);

      // What a topics refresh or a script clamp does in the background.
      controller.batchUpdateFilters(topicIds: {1, 2, 3});

      expect(controller.isLessonActive, isTrue);
      expect(controller.exercises, hasLength(2));
    });

    test('a failed load says so, so the old workout is not started instead',
        () async {
      // The review workout on the hub; a new lesson is asked for.
      controller.debugSeedDisplayedWorkoutForTest(
        exercises: [sampleExercise(id: 1)],
      );

      // Without a signed-in user the load fails, as `/lessons/generate` can.
      final applied =
          await controller.generateWorkout(cardsToLearn: 4, cardMode: 'new');

      expect(applied, isFalse);
      // The old cards stay on the hub: only the result tells them apart.
      expect(controller.exercises, hasLength(1));
    });

    test('nothing is loaded under a report card', () async {
      mockAudioPlayerChannels(); // finishing stops the lesson's audio
      final exercises = [sampleExercise(id: 1)];
      controller.debugSeedDisplayedWorkoutForTest(exercises: exercises);
      expect(controller.startLesson(), isTrue);
      await controller.finishLesson();
      expect(controller.showReportCard, isTrue);

      expect(
        await controller.generateWorkout(cardsToLearn: 4, cardMode: 'new'),
        isFalse,
      );
      expect(await controller.loadNewCards(cardMode: 'new'), isFalse);

      expect(controller.showReportCard, isTrue);
      expect(controller.exercises, hasLength(1));
      expect(controller.cardMode, 'learned');
    });

    test('nothing is loaded under a running lesson', () async {
      final exercises = [sampleExercise(id: 1)];
      controller.debugSeedDisplayedWorkoutForTest(exercises: exercises);
      expect(controller.startLesson(), isTrue);

      // A hub refresh that would replace the cards and the lesson's kind.
      await controller.generateWorkout(cardsToLearn: 4, cardMode: 'new');
      await controller.loadNewCards(cardMode: 'new');

      expect(controller.isLessonActive, isTrue);
      expect(controller.exercises, hasLength(1));
      expect(controller.cardMode, 'learned');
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
