part of 'learn_screen.dart';

extension _LearnScreenStateLessonLifecycleCoordinator on LearnScreenState {
  Future<void> _handleFinishLesson() async {
    // The word exercises are done: the lesson's theory cards first, if it has any.
    if (_controller.startTheoryPhase()) return;
    _lastFinishedLessonScenario = _controller.activeLessonScenario;
    // Finish the lesson (shows report card and starts DB update)
    await _controller.finishLesson();
    // Don't refresh here — keep the report visible. Hub refresh starts when
    // Done is tapped, after the report has already been dismissed.
  }

  void _handleReportCardDone() {
    // Return to the cards hub immediately. Lesson sync and hub refresh keep
    // running in the background; starting another lesson still awaits them.
    _controller.dismissReportCard();
    unawaited(_refreshAfterLessonSync());
    if (mounted) _mutateState(() {});
  }

  /// Refresh all Learn-tab data that depends on lesson sync results.
  Future<void> _refreshAfterLessonSync() async {
    if (_postLessonSyncInFlight != null) {
      await _postLessonSyncInFlight;
      return;
    }
    final completer = Completer<void>();
    _postLessonSyncInFlight = completer.future;
    try {
      await _controller.waitForDbUpdate();
      final scenario = _lastFinishedLessonScenario;
      // Do not call authProvider.refreshUser() here: it would notify and trigger
      // _onAuthChanged -> _initializeController(), racing with workout refresh.
      await _controller.refreshUser();
      await _loadLeitnerDistribution();
      await _runWorkoutRefresh(
        LearnWorkoutRefreshTrigger.lessonFinish,
        finishedScenario: scenario,
      );
      _lastFinishedLessonScenario = null;
    } finally {
      completer.complete();
      _postLessonSyncInFlight = null;
      if (mounted) {
        _mutateState(() => _lessonStartSnapshotOverride = null);
      }
    }
  }
}
