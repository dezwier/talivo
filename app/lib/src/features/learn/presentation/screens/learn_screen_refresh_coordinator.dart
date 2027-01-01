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
    if (_userCardsDataRefreshNotifier.isDueOnly) {
      if (widget.isCurrentTab && _canRefreshHub) {
        unawaited(_refreshDueCounts(cardsFellDue: true));
      } else {
        // The hub does it once it is shown, or its lesson is over.
        unawaited(_controller.markCardsDue());
      }
      return;
    }
    // The packs wait for the next moment. Only a hub in view loads its counts again; another
    // one does when it is shown, and a lesson when it ends.
    unawaited(_controller.markCardsChanged());
    if (!widget.isCurrentTab || _controller.isLessonActive) return;
    unawaited(_loadLeitnerDistribution());
    unawaited(_controller.loadAccessibleCardCount());
  }

  /// The hub is loaded and at rest: no lesson, no language switch, not starting up.
  bool get _canRefreshHub =>
      _hasPerformedInitialLoad &&
      _controller.currentUser != null &&
      !_controller.isLessonActive &&
      !_isLanguageSwitchInProgress &&
      !_learnHubLessonActionsPending &&
      !_isInitializingController;

  /// Connected again: the waiting lessons go first, then the hub loads what it missed. During a
  /// lesson only the packs are topped up; its end loads the rest.
  void _onConnectivityChanged() {
    final isOnline = _connectivityProviderRef.isOnline;
    final isRestored = isOnline && !_wasOnline;
    _wasOnline = isOnline;
    if (!isRestored) return;
    _controller.clearLoadError();
    if (_learningScriptOptions.isEmpty) unawaited(_loadLearningScriptsForFilter());
    unawaited(_controller.sendSavedLessons(() {
      if (!mounted) return;
      if (_canRefreshHub) {
        unawaited(_handleRefresh());
      } else if (_controller.isLessonActive) {
        unawaited(_controller.topUpPacks());
      }
    }));
  }

  Future<void> _pullToRefresh() => _handleRefresh(LearnWorkoutRefreshTrigger.pullToRefresh);

  Future<void> _handleRefresh([
    LearnWorkoutRefreshTrigger trigger = LearnWorkoutRefreshTrigger.hubRefresh,
  ]) async {
    if (_lessonStartSnapshotOverride != null && mounted) {
      _mutateState(() => _lessonStartSnapshotOverride = null);
    }
    await _learnUnknownFilters();
    if (!mounted) return;
    await Future.wait([
      _loadLeitnerDistribution(),
      _controller.loadAccessibleCardCount(),
    ]);
    // An error screen must not cover the lessons on the device.
    if (_usesKept) _controller.clearLoadError();
    _runWorkoutRefresh(trigger);
  }

  /// [cardsFellDue]: also a fresh Review pack is out of date.
  Future<void> _refreshDueCounts({bool cardsFellDue = false}) async {
    await _learnUnknownFilters();
    if (!mounted) return;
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
