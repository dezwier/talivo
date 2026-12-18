part of 'learn_screen.dart';

extension _LearnScreenStateBootstrapCoordinator on LearnScreenState {
  /// Call when Learn shell is present so splash can dismiss.
  /// We intentionally do not wait for full lesson/Leitner network load.
  void _maybeSignalInitialPageReady() {
    if (_hasSignalledSplashReady || !mounted) return;
    if (!widget.isCurrentTab || _controller.currentUser == null) return;
    _hasSignalledSplashReady = true;
    Provider.of<SplashHoldProvider>(context, listen: false)
        .setInitialPageReady(true);
  }

  /// Waits for topics, learning scripts, and persisted filter prefs before the
  /// first workout fetch so cold start does not generate with empty topic ids.
  Future<void> _prepareLearnFiltersBeforeWorkoutLoad(
    TopicsProvider topicsProvider,
  ) async {
    await topicsProvider.whenFirstLoadCompleted
        .timeout(const Duration(seconds: 15), onTimeout: () {});
    if (!mounted) return;
    await _loadTopics(topicsProvider);
    if (!mounted) return;
    await _loadLearningScriptsForFilter();
    if (!mounted) return;
    // [_loadTopics] may have applied prefs before script rows existed; re-apply
    // now that [_learningScriptOptions] matches the learning language.
    _topicFilterPrefsAppliedKey = null;
    await _ensureLearnFilterSheetPrefsApplied(
      topicsProvider.topics,
      validScriptCodes: _scriptCodesForPrefsClamp(),
    );
    if (!mounted) return;
    _learnFiltersReady = true;
    if (_leitnerWaitsForFilters) {
      _leitnerWaitsForFilters = false;
      unawaited(_loadLeitnerDistribution());
    }
  }

  void _initializeController() {
    if (_isInitializingController) return;
    _isInitializingController = true;

    final user = _controller.currentUser;
    final learningLanguage = _controller.learningLanguage;
    final shouldLoadLeitner =
        user != null && learningLanguage != null && learningLanguage.isNotEmpty;
    if (shouldLoadLeitner && mounted && widget.isCurrentTab) {
      _mutateState(() {
        _isLoadingLeitner = true;
      });
      _loadLeitnerDistribution();
    }
    _controller.initialize().whenComplete(() {
      unawaited(_runWorkoutRefresh(LearnWorkoutRefreshTrigger.coldStart));
      if (mounted) {
        _mutateState(() {
          _isInitializingController = false;
        });
        _maybeSignalInitialPageReady();
      }
    });
  }
}
