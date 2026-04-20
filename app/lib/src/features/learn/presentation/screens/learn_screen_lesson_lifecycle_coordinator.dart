part of 'learn_screen.dart';

extension _LearnScreenStateLessonLifecycleCoordinator on _LearnScreenState {
  Future<void> _handleFinishLesson() async {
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
    // Do not call authProvider.refreshUser() here: it would notify and trigger
    // _onAuthChanged -> _initializeController(), starting a second loadNewCards()
    // that races with the single refresh() below.
    await _controller.refreshUser();
    await _loadLeitnerDistribution();
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }

    // Single setState at the end to reduce "reloading multiple times" feeling
    if (mounted) {
      _mutateState(() {});
    }
  }
}
