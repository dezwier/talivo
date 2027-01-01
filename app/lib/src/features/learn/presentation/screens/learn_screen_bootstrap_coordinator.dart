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
    await _waitForFirstTopics(topicsProvider);
    if (!mounted) return;
    await _loadTopics(topicsProvider);
    if (!mounted) return;
    await _loadLearningScriptsForFilter();
    if (!mounted) return;
    // [_loadTopics] may have applied prefs before script rows existed; re-apply
    // now that [_learningScriptOptions] matches the learning language.
    _topicFilterPrefsAppliedKey = null;
    await _ensureLearnFilterSheetPrefsApplied(
      validScriptCodes: _scriptCodesForPrefsClamp(),
    );
    if (!mounted) return;
    final unknown = topicsProvider.topics.isEmpty &&
        (!_connectivityProviderRef.isOnline || topicsProvider.errorMessage != null);
    _mutateState(() {
      _controller.filtersUnknown = unknown;
      _controller.filtersReady = !unknown;
    });
    if (_leitnerWaitsForFilters) {
      _leitnerWaitsForFilters = false;
      unawaited(_loadLeitnerDistribution());
    }
  }

  /// Waits for the first decks: from the device, else from the API for at most 15 seconds. Without
  /// a connection only the device can answer, which takes no time.
  Future<void> _waitForFirstTopics(TopicsProvider topicsProvider) async {
    final done = Completer<void>();
    void finish() {
      if (!done.isCompleted) done.complete();
    }

    Timer? limit;
    void startLimit() {
      limit?.cancel();
      limit = Timer(Duration(seconds: _connectivityProviderRef.isOnline ? 15 : 1), finish);
    }

    startLimit();
    _connectivityProviderRef.addListener(startLimit);
    unawaited(topicsProvider.whenFirstLoadCompleted.then((_) => finish()));
    await done.future;
    limit?.cancel();
    _connectivityProviderRef.removeListener(startLimit);
  }

  /// The decks could not be loaded before ([LearnController.filtersUnknown]): they are now, and the
  /// saved filters applied, before anything is fetched for them.
  Future<void> _learnUnknownFilters() {
    if (!_controller.filtersUnknown || !_connectivityProviderRef.isOnline) return Future.value();
    return _unknownFiltersRetry ??= () async {
      if (_topicsProviderRef.topics.isEmpty) await _topicsProviderRef.refresh();
      if (mounted) await _prepareLearnFiltersBeforeWorkoutLoad(_topicsProviderRef);
    }().whenComplete(() => _unknownFiltersRetry = null);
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
      _runWorkoutRefresh(LearnWorkoutRefreshTrigger.coldStart);
      if (mounted) {
        _mutateState(() {
          _isInitializingController = false;
        });
        _maybeSignalInitialPageReady();
      }
    });
  }
}
