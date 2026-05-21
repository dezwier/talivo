import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';

enum LearnWorkoutRefreshTrigger {
  languageSwitch,
  coldStart,
  lessonFinish,
  pullToRefresh,
}

/// Centralized workout cache refresh rules for the Learn hub.
class LearnWorkoutRefreshPolicy {
  LearnWorkoutRefreshPolicy._();

  static const allModes = ['learned', 'new', 'practice'];

  /// Card modes to invalidate and prefetch after a lesson ends.
  static List<String> modesForFinishedScenario(LessonScenario? scenario) {
    if (scenario == LessonScenario.newCards) {
      return const ['new', 'practice'];
    }
    if (scenario == LessonScenario.practiceCards) {
      return const ['practice'];
    }
    return const ['learned', 'practice'];
  }

  static LearnWorkoutRefreshConfig configFor(
    LearnWorkoutRefreshTrigger trigger, {
    LessonScenario? finishedScenario,
  }) {
    switch (trigger) {
      case LearnWorkoutRefreshTrigger.languageSwitch:
        return const LearnWorkoutRefreshConfig(
          invalidateAll: true,
          modesToPrefetch: allModes,
          showTopProgress: true,
        );
      case LearnWorkoutRefreshTrigger.coldStart:
        return const LearnWorkoutRefreshConfig(
          modesToPrefetch: allModes,
          showTopProgress: true,
        );
      case LearnWorkoutRefreshTrigger.pullToRefresh:
        return const LearnWorkoutRefreshConfig(
          invalidateAll: true,
          modesToPrefetch: allModes,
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
  final bool showTopProgress;
  final bool clearDisplayedWorkout;

  const LearnWorkoutRefreshConfig({
    this.invalidateAll = false,
    required this.modesToPrefetch,
    this.showTopProgress = false,
    this.clearDisplayedWorkout = false,
  });
}
