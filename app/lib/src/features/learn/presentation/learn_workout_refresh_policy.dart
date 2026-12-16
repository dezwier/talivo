import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';

enum LearnWorkoutRefreshTrigger {
  languageSwitch,
  coldStart,
  lessonFinish,
  pullToRefresh,

  /// Theory cards answered on the Course tab: the cached review may still ask them.
  courseAnswered,
}

/// Centralized workout cache refresh rules for the Learn hub.
class LearnWorkoutRefreshPolicy {
  LearnWorkoutRefreshPolicy._();

  static const allModes = ['learned', 'new', 'practice'];

  /// Card modes to invalidate and prefetch after a lesson ends.
  ///
  /// `learned` (review) is always included. The yellow review button is enabled
  /// from a freshly loaded Leitner due-count, which can become > 0 while a
  /// lesson is in progress. The in-memory review workout is often still the
  /// empty prefetch from before those cards were due; starting from that cache
  /// does not activate a lesson.
  static List<String> modesForFinishedScenario(LessonScenario? scenario) {
    if (scenario == LessonScenario.newCards) {
      return allModes;
    }
    return const ['learned', 'practice'];
  }

  static LearnWorkoutRefreshConfig configFor(
    LearnWorkoutRefreshTrigger trigger, {
    LessonScenario? finishedScenario,
  }) {
    switch (trigger) {
      case LearnWorkoutRefreshTrigger.languageSwitch:
        // Only warm the default hub mode; new/practice load on demand when selected.
        return const LearnWorkoutRefreshConfig(
          invalidateAll: true,
          modesToPrefetch: ['learned'],
        );
      case LearnWorkoutRefreshTrigger.coldStart:
        // Only warm the default hub mode; new/practice load on demand.
        return const LearnWorkoutRefreshConfig(
          modesToPrefetch: ['learned'],
        );
      case LearnWorkoutRefreshTrigger.pullToRefresh:
        return const LearnWorkoutRefreshConfig(
          invalidateAll: true,
          modesToPrefetch: allModes,
        );
      case LearnWorkoutRefreshTrigger.courseAnswered:
        return const LearnWorkoutRefreshConfig(
          modesToPrefetch: ['learned'],
          clearDisplayedWorkout: true,
        );
      case LearnWorkoutRefreshTrigger.lessonFinish:
        return LearnWorkoutRefreshConfig(
          modesToPrefetch: modesForFinishedScenario(finishedScenario),
          clearDisplayedWorkout: true,
        );
    }
  }
}

class LearnWorkoutRefreshConfig {
  final bool invalidateAll;
  final List<String> modesToPrefetch;
  final bool clearDisplayedWorkout;

  const LearnWorkoutRefreshConfig({
    this.invalidateAll = false,
    required this.modesToPrefetch,
    this.clearDisplayedWorkout = false,
  });
}
