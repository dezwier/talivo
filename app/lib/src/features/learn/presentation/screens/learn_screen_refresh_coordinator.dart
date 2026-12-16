part of 'learn_screen.dart';

extension _LearnScreenRefreshCoordinator on LearnScreenState {
  void _onControllerChanged() {
    if (mounted) {
      _mutateState(() {});
    }
  }

  void _onUserCardsDataRefresh() {
    if (!mounted) return;
    if (_controller.currentUser == null) return;
    unawaited(_handleRefresh());
  }

  /// Theory cards answered on the Course tab: a cached review may still ask them.
  void _onCourseAnswered() {
    if (!mounted || !_lessonCompletionNotifierRef.lastFromCourse) return;
    if (_controller.currentUser == null || _controller.isLessonActive) return;
    unawaited(_runWorkoutRefresh(LearnWorkoutRefreshTrigger.courseAnswered));
  }

  Future<void> _handleRefresh() async {
    if (_lessonStartSnapshotOverride != null && mounted) {
      _mutateState(() => _lessonStartSnapshotOverride = null);
    }
    await Future.wait([
      _loadLeitnerDistribution(force: true),
      _controller.loadAccessibleCardCount(),
    ]);
    await _runWorkoutRefresh(LearnWorkoutRefreshTrigger.pullToRefresh);
  }

  Future<void> _refreshDueCounts() async {
    await _loadLeitnerDistribution(force: true);
    if (!mounted) return;
    if (LessonCountsSummary.dueCount(_leitnerDistribution) > 0) {
      unawaited(
        _controller.prefetchWorkoutsForModes(cardModes: const ['learned']),
      );
    }
  }

  void _scheduleDueCountRefresh(LeitnerDistribution? distribution) {
    _dueCountRefreshTimer?.cancel();
    _dueCountRefreshTimer = null;
    final delay = delayUntilDueCountRefresh(
      now: DateTime.now(),
      firstNextReviewAt: distribution?.firstNextReviewAt,
    );
    if (delay == null || delay <= Duration.zero) return;
    _dueCountRefreshTimer = Timer(delay, () {
      if (!mounted) return;
      unawaited(_refreshDueCounts());
    });
  }

  Future<void> _handleConfigUpdated() async {
    if (_lessonStartSnapshotOverride != null && mounted) {
      _mutateState(() => _lessonStartSnapshotOverride = null);
    }
    // Reload user data from SharedPreferences to get updated Leitner config
    await _controller.refreshUser();
    // Refresh Leitner distribution with new config
    await _loadLeitnerDistribution();
    // Refresh lesson counts and next lesson (due cards count may have changed after SRS recomputation)
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }
    // Trigger UI update
    if (mounted) {
      _mutateState(() {});
    }
  }

  Future<void> _afterShellSharedFilterApplyLearn() async {
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }
    await _loadLeitnerDistribution();
  }

  void _handleSearchQueryChanged(String query) {
    _controller.setSearchQuery(query);
    _searchLeitnerDebounceTimer?.cancel();

    if (query.trim().isEmpty) {
      unawaited(_loadLeitnerDistribution());
      return;
    }

    _searchLeitnerDebounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      unawaited(_loadLeitnerDistribution());
    });
  }
}
