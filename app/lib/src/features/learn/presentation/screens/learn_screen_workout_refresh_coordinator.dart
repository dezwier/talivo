part of 'learn_screen.dart';

extension _LearnScreenStateWorkoutRefreshCoordinator on _LearnScreenState {
  Future<void> _runWorkoutRefresh(
    LearnWorkoutRefreshTrigger trigger, {
    LessonScenario? finishedScenario,
  }) async {
    if (_controller.currentUser == null) return;

    final config = LearnWorkoutRefreshPolicy.configFor(
      trigger,
      finishedScenario: finishedScenario,
    );
    if (config.modesToPrefetch.isEmpty) return;

    if (config.invalidateAll) {
      _controller.invalidateAllWorkouts();
    } else {
      _controller.invalidateWorkoutsForModes(
        config.modesToPrefetch,
        clearDisplayed: config.clearDisplayedWorkout,
      );
    }

    if (!mounted) return;
    if (config.showTopProgress) {
      _mutateState(() => _workoutPrefetchInProgress = true);
    }
    try {
      await _controller.prefetchWorkoutsForModes(
        cardModes: config.modesToPrefetch,
      );
    } finally {
      if (mounted && config.showTopProgress) {
        _mutateState(() => _workoutPrefetchInProgress = false);
      }
    }
  }
}
