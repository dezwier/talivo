import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/learn_workout_refresh_policy.dart';

void main() {
  group('LearnWorkoutRefreshPolicy.modesForFinishedScenario', () {
    test('new lesson refreshes new, practice, and learned', () {
      expect(
        LearnWorkoutRefreshPolicy.modesForFinishedScenario(
          LessonScenario.newCards,
        ),
        LearnWorkoutRefreshPolicy.allModes,
      );
    });

    test('practice lesson refreshes learned and practice', () {
      expect(
        LearnWorkoutRefreshPolicy.modesForFinishedScenario(
          LessonScenario.practiceCards,
        ),
        ['learned', 'practice'],
      );
    });

    test('review lesson refreshes learned and practice', () {
      expect(
        LearnWorkoutRefreshPolicy.modesForFinishedScenario(
          LessonScenario.reviewCards,
        ),
        ['learned', 'practice'],
      );
    });

    test('null scenario defaults to review refresh modes', () {
      expect(
        LearnWorkoutRefreshPolicy.modesForFinishedScenario(null),
        ['learned', 'practice'],
      );
    });
  });

  group('LearnWorkoutRefreshPolicy.configFor', () {
    test('cold start prefetches learned only without invalidating', () {
      final config = LearnWorkoutRefreshPolicy.configFor(
        LearnWorkoutRefreshTrigger.coldStart,
      );
      expect(config.invalidateAll, isFalse);
      expect(config.modesToPrefetch, ['learned']);
      expect(config.clearDisplayedWorkout, isFalse);
    });

    test('language switch invalidates all and prefetches learned only', () {
      final config = LearnWorkoutRefreshPolicy.configFor(
        LearnWorkoutRefreshTrigger.languageSwitch,
      );
      expect(config.invalidateAll, isTrue);
      expect(config.modesToPrefetch, ['learned']);
    });

    test('pull down invalidates all and prefetches all modes', () {
      final config = LearnWorkoutRefreshPolicy.configFor(
        LearnWorkoutRefreshTrigger.pullToRefresh,
      );
      expect(config.invalidateAll, isTrue);
      expect(config.modesToPrefetch, LearnWorkoutRefreshPolicy.allModes);
    });

    test('lesson finish after new cards also refreshes learned (review)', () {
      final config = LearnWorkoutRefreshPolicy.configFor(
        LearnWorkoutRefreshTrigger.lessonFinish,
        finishedScenario: LessonScenario.newCards,
      );
      expect(config.invalidateAll, isFalse);
      expect(config.modesToPrefetch, LearnWorkoutRefreshPolicy.allModes);
      expect(config.clearDisplayedWorkout, isTrue);
    });

    test('lesson finish clears displayed workout for affected modes', () {
      final config = LearnWorkoutRefreshPolicy.configFor(
        LearnWorkoutRefreshTrigger.lessonFinish,
        finishedScenario: LessonScenario.reviewCards,
      );
      expect(config.invalidateAll, isFalse);
      expect(config.modesToPrefetch, ['learned', 'practice']);
      expect(config.clearDisplayedWorkout, isTrue);
    });
  });

  test('Course answers: the review workout is dropped, also from the hub, and loaded again', () {
    final config = LearnWorkoutRefreshPolicy.configFor(LearnWorkoutRefreshTrigger.courseAnswered);
    expect(config.invalidateAll, isFalse);
    expect(config.modesToPrefetch, ['learned']);
    expect(config.clearDisplayedWorkout, isTrue);
  });
}
