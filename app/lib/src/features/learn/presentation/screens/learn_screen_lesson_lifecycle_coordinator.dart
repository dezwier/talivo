part of 'learn_screen.dart';

extension _LearnScreenStateLessonLifecycleCoordinator on _LearnScreenState {
  List<String> _cacheModesForFinishedScenario(LessonScenario? scenario) {
    if (scenario == LessonScenario.newCards) {
      return const ['new', 'practice'];
    }
    if (scenario == LessonScenario.practiceCards) {
      return const ['practice'];
    }
    return const ['learned'];
  }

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
    final refreshModes = _cacheModesForFinishedScenario(scenario);
    _controller.invalidateWorkoutsForModes(refreshModes);
    // Do not call authProvider.refreshUser() here: it would notify and trigger
    // _onAuthChanged -> _initializeController(), starting a second loadNewCards()
    // that races with the single refresh() below.
    await _controller.refreshUser();
    await _loadLeitnerDistribution();
    final cardsToLearn = _getCurrentWidgetSettings != null
        ? (_getCurrentWidgetSettings!()['cardsToLearn'] as int)
        : _controller.cardsToLearn;
    // Always restore Learn hub in review mode after any lesson/report flow.
    // This prevents practice-mode filters from leaking into counters/button enablement.
    await _controller.refresh(
      cardsToLearn: cardsToLearn,
      cardMode: 'learned',
    );
    await _controller.prefetchWorkoutsForModes(
      cardModes: refreshModes,
      forceRefresh: true,
    );
    _lastFinishedLessonScenario = null;

    // Single setState at the end to reduce "reloading multiple times" feeling
    if (mounted) {
      _mutateState(() {});
    }
    } finally {
      completer.complete();
      _postLessonSyncInFlight = null;
    }
  }
}
