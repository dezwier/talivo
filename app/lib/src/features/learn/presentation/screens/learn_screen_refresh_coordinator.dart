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
    // The packs wait for the next moment. Only a hub in view loads its counts again; another
    // one does when it is shown, and a lesson when it ends.
    unawaited(_controller.markCardsChanged());
    if (!widget.isCurrentTab || _controller.isLessonActive) return;
    unawaited(_loadLeitnerDistribution());
    unawaited(_controller.loadAccessibleCardCount());
  }

  /// Connected again: the waiting lessons go first, then the hub loads what it missed.
  void _onConnectivityChanged() {
    final isOnline = _connectivityProviderRef.isOnline;
    final isRestored = isOnline && !_wasOnline;
    _wasOnline = isOnline;
    if (!isRestored) return;
    unawaited(_controller.sendSavedLessons(() {
      if (!mounted || !_hasPerformedInitialLoad || _controller.currentUser == null) return;
      unawaited(_handleRefresh());
    }));
  }

  Future<void> _pullToRefresh() => _handleRefresh(LearnWorkoutRefreshTrigger.pullToRefresh);

  Future<void> _handleRefresh([
    LearnWorkoutRefreshTrigger trigger = LearnWorkoutRefreshTrigger.hubRefresh,
  ]) async {
    if (_lessonStartSnapshotOverride != null && mounted) {
      _mutateState(() => _lessonStartSnapshotOverride = null);
    }
    await Future.wait([
      _loadLeitnerDistribution(),
      _controller.loadAccessibleCardCount(),
    ]);
    _runWorkoutRefresh(trigger);
  }

  /// [cardsFellDue]: also a fresh Review pack is out of date.
  Future<void> _refreshDueCounts({bool cardsFellDue = false}) async {
    await _loadLeitnerDistribution();
    if (!mounted) return;
    if (LessonCountsSummary.dueCount(_leitnerDistribution) > 0) {
      unawaited(
        _controller.topUpPacks(cardModes: const ['learned'], force: cardsFellDue),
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
      unawaited(_refreshDueCounts(cardsFellDue: true));
    });
  }

  Future<void> _afterShellSharedFilterApplyLearn() async {
    // Not awaited: the bins do not wait for the packs.
    unawaited(_controller.topUpPacks());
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
