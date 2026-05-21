import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/learn_workout_refresh_policy.dart';

void main() {
  group('LearnWorkoutRefreshPolicy.modesForFinishedScenario', () {
    test('new lesson refreshes new and practice', () {
      expect(
        LearnWorkoutRefreshPolicy.modesForFinishedScenario(
          LessonScenario.newCards,
        ),
        ['new', 'practice'],
      );
    });

    test('practice lesson refreshes practice only', () {
      expect(
        LearnWorkoutRefreshPolicy.modesForFinishedScenario(
          LessonScenario.practiceCards,
        ),
        ['practice'],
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
    test('cold start prefetches all modes without invalidating', () {
      final config = LearnWorkoutRefreshPolicy.configFor(
        LearnWorkoutRefreshTrigger.coldStart,
      );
      expect(config.invalidateAll, isFalse);
      expect(config.modesToPrefetch, LearnWorkoutRefreshPolicy.allModes);
      expect(config.clearDisplayedWorkout, isFalse);
    });

    test('language switch invalidates all and prefetches all modes', () {
      final config = LearnWorkoutRefreshPolicy.configFor(
        LearnWorkoutRefreshTrigger.languageSwitch,
      );
      expect(config.invalidateAll, isTrue);
      expect(config.modesToPrefetch, LearnWorkoutRefreshPolicy.allModes);
    });

    test('pull down invalidates all and prefetches all modes', () {
      final config = LearnWorkoutRefreshPolicy.configFor(
        LearnWorkoutRefreshTrigger.pullToRefresh,
      );
      expect(config.invalidateAll, isTrue);
      expect(config.modesToPrefetch, LearnWorkoutRefreshPolicy.allModes);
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
}
