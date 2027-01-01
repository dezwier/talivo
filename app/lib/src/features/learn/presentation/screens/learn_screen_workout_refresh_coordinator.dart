part of 'learn_screen.dart';

extension _LearnScreenStateWorkoutRefreshCoordinator on LearnScreenState {
  Future<void> _runWorkoutRefresh(
    LearnWorkoutRefreshTrigger trigger, {
    LessonScenario? finishedScenario,
  }) async {
    if (_controller.currentUser == null) return;

    final config = LearnWorkoutRefreshPolicy.configFor(
      trigger,
      finishedScenario: finishedScenario,
    );
    unawaited(
      _controller.topUpPacks(
        cardModes: config.modesToPrefetch,
        force: trigger == LearnWorkoutRefreshTrigger.pullToRefresh,
      ),
    );
  }
}
