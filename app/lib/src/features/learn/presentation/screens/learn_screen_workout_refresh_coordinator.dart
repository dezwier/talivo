part of 'learn_screen.dart';

/// The moments of the Learn hub at which the lesson packs are topped up.
enum LearnWorkoutRefreshTrigger {
  languageSwitch,
  coldStart,
  lessonFinish,

  /// The app came back, the connection came back, or the cards or decks changed.
  hubRefresh,
  pullToRefresh,
}

extension _LearnScreenStateWorkoutRefreshCoordinator on LearnScreenState {
  /// Not awaited by anyone: the hub does not wait for a pack.
  void _runWorkoutRefresh(LearnWorkoutRefreshTrigger trigger) =>
      unawaited(_controller.topUpPacks(force: trigger == LearnWorkoutRefreshTrigger.pullToRefresh));
}
