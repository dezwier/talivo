part of 'learn_screen.dart';

extension _LearnScreenStateLessonLifecycleCoordinator on LearnScreenState {
  Future<void> _handleFinishLesson() async {
    // Finish the lesson (shows report card and starts DB update)
    await _controller.finishLesson();
    // Don't refresh here — keep the report visible. Hub refresh starts when
    // Done is tapped, after the report has already been dismissed.
  }

  void _handleReportCardDone() {
    // Return to the cards hub immediately. Lesson sync and hub refresh keep
    // running in the background; only a lesson that must be fetched awaits them.
    _controller.dismissReportCard();
    unawaited(_refreshAfterLessonSync());
    if (mounted) _mutateState(() {});
  }

  /// Refresh all Learn-tab data that depends on lesson sync results.
  Future<void> _refreshAfterLessonSync() async {
    // Of the lesson before: that refresh may not count this one.
    while (_postLessonSyncInFlight != null) {
      await _postLessonSyncInFlight;
    }
    final completer = Completer<void>();
    _postLessonSyncInFlight = completer.future;
    try {
      await _controller.waitForDbUpdate();
      // Do not call authProvider.refreshUser() here: it would notify and trigger
      // _onAuthChanged -> _initializeController(), racing with workout refresh.
      await _controller.refreshUser();
      await _loadLeitnerDistribution();
      _runWorkoutRefresh(LearnWorkoutRefreshTrigger.lessonFinish);
    } finally {
      completer.complete();
      _postLessonSyncInFlight = null;
      if (mounted) {
        _mutateState(() => _lessonStartSnapshotOverride = null);
      }
    }
  }
}
