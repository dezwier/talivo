part of 'learn_screen.dart';

extension _LearnScreenStateLessonLifecycleCoordinator on _LearnScreenState {
  Future<void> _handleFinishLesson() async {
    _lastFinishedLessonScenario = _controller.activeLessonScenario;
    // Finish the lesson (shows report card and starts DB update)
    await _controller.finishLesson();
    // Note: We don't refresh data here - we wait until user clicks "Done" on report card
    // This ensures the report card stays visible and data is refreshed after dismissal
  }

  Future<void> _handleReportCardDone() async {
    await _controller.waitForDbUpdate();

    _controller.dismissReportCard();

    await _refreshAfterLessonSync();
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
      if (_lessonStartSnapshotOverride != null && mounted) {
        _mutateState(() => _lessonStartSnapshotOverride = null);
      }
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

      if (mounted) {
        _mutateState(() {});
      }
    } finally {
      completer.complete();
      _postLessonSyncInFlight = null;
    }
  }
}
