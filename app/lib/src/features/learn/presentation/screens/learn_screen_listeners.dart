part of 'learn_screen.dart';

/// Listener wiring for [LearnScreenState].
///
/// Holds the auth/topics/languages provider callbacks (`_on…`) plus the
/// language-switch refresh orchestration they trigger. These all live as a
/// `part` so the State class stays focused on bootstrap and `build`.
extension _LearnScreenStateListeners on LearnScreenState {
  void _onAuthInitialized() {
    if (!_hasPerformedInitialLoad) return;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (!authProvider.isInitializing) {
      authProvider.removeListener(_onAuthInitializedListener);
      unawaited(() async {
        if (!mounted) return;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await _prepareLearnFiltersBeforeWorkoutLoad(topicsProvider);
        if (!mounted) return;
        _initializeController();
      }());
    }
  }

  Future<void> _onAuthChanged() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    final currentUserId = currentUser?.id;
    final transition = detectUserLanguageTransition(
      previousUserId: _previousUserId,
      currentUserId: currentUserId,
      previousLangNative: _previousLangNative,
      previousLangLearning: _previousLangLearning,
      currentLangNative: currentUser?.langNative,
      currentLangLearning: currentUser?.langLearning,
    );

    if (authProvider.isLoggedIn) {
      final languagesChanged = transition.languagesChangedForSameUser;

      // Freeze before any await so the hub never paints a cleared empty state.
      if (transition.sameUser && languagesChanged && mounted) {
        final switchToken = _languageSwitchCoordinator.beginSwitch();
        _beginLanguageSwitchUiFreeze();
        _controller.clearDisplayedStateForLanguageSwitch();
        await _controller.refreshUser();
        if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) {
          _previousUserId = currentUserId;
          _previousLangNative = currentUser?.langNative;
          _previousLangLearning = currentUser?.langLearning;
          return;
        }
        await _runLanguageSwitchRefresh(switchToken);
      } else {
        await _controller.refreshUser();
        // Only init when we have no lesson data yet (avoids 2nd/3rd init when auth notifies again on restart).
        if (_controller.concepts.isEmpty &&
            _controller.totalConceptsCount == 0 &&
            !languagesChanged &&
            _hasPerformedInitialLoad) {
          unawaited(() async {
            if (!mounted) return;
            final topicsProvider =
                Provider.of<TopicsProvider>(context, listen: false);
            await _prepareLearnFiltersBeforeWorkoutLoad(topicsProvider);
            if (!mounted) return;
            _initializeController();
          }());
        }
      }
    } else {
      // User logged out - clear Leitner distribution and allow re-init on next login
      _topicFilterPrefsAppliedKey = null;
      if (mounted) {
        _mutateState(() {
          _leitnerDistribution = null;
          _leitnerIsKept = false;
          _isLoadingLeitner = false;
          _isInitializingController = false;
        });
        _scheduleDueCountRefresh(null);
      }
    }

    _previousUserId = currentUserId;
    _previousLangNative = currentUser?.langNative;
    _previousLangLearning = currentUser?.langLearning;
  }

  void _beginLanguageSwitchUiFreeze() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    _mutateState(() {
      _isLanguageSwitchInProgress = true;
      _learnHubLessonActionsPending = true;
      _frozenIsLoggedOut = !authProvider.isLoggedIn;
      _frozenErrorMessage = _controller.errorHeldThroughLanguageSwitch;
      _frozenShowReportCard = _controller.showReportCard;
      _frozenIsLessonActive = _controller.isLessonActive;
      _frozenLearnStartSnapshot = LearnStartSnapshot.fromState(
        controller: _controller,
        leitnerDistribution: _leitnerDistribution,
        isLoadingLeitner: _isLoadingLeitner,
      );
      _isLoadingLeitner = true;
      // Drop script rows from the previous learning language so prefs clamp /
      // prefs apply use options for the new language only.
      _learningScriptOptions = [];
    });
  }

  Future<void> _runLanguageSwitchRefresh(int switchToken) async {
    // Clear script selection when language changes to avoid stale codes from previous language.
    _controller.batchUpdateFilters(learningScriptCodes: <String>{});
    var didCompleteSwitchLoad = false;
    try {
      final topicsProvider =
          Provider.of<TopicsProvider>(context, listen: false);
      // Skip prefs here — script rows are empty; apply once after scripts load.
      await _loadTopics(topicsProvider, applyFilterPrefs: false);
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) {
        return;
      }

      await _loadLearningScriptsForFilter();
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) {
        return;
      }

      _topicFilterPrefsAppliedKey = null;
      await _ensureLearnFilterSheetPrefsApplied(
        validScriptCodes: _scriptCodesForPrefsClamp(),
      );
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) {
        return;
      }
      _controller.filtersReady = true;

      await _loadLeitnerDistribution();
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) {
        return;
      }
      // While still frozen, refresh snapshot so the chart shows the new language's bins.
      if (mounted && _languageSwitchCoordinator.isCurrent(switchToken)) {
        _mutateState(() {
          _frozenLearnStartSnapshot = LearnStartSnapshot.fromState(
            controller: _controller,
            leitnerDistribution: _leitnerDistribution,
            isLoadingLeitner: _isLoadingLeitner,
          );
        });
      }
      await _waitForNextFrame();
      didCompleteSwitchLoad = true;
    } finally {
      if (mounted && _languageSwitchCoordinator.isCurrent(switchToken)) {
        _mutateState(() {
          _isLanguageSwitchInProgress = false;
          _frozenLearnStartSnapshot = null;
          _frozenErrorMessage = null;
          _frozenShowReportCard = null;
          _frozenIsLessonActive = null;
          _frozenIsLoggedOut = null;
          _learnHubLessonActionsPending = false;
        });
      }
    }
    if (didCompleteSwitchLoad &&
        mounted &&
        _languageSwitchCoordinator.isCurrent(switchToken)) {
      _runWorkoutRefresh(LearnWorkoutRefreshTrigger.languageSwitch);
    }
  }

  Future<void> _waitForNextFrame() {
    final completer = Completer<void>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      completer.complete();
    });
    return completer.future;
  }

  void _onTopicsChanged() {
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final loading = _loadTopics(topicsProvider);
    // Only refresh when the set of available topic IDs actually changed (e.g. new topic followed),
    // not on first sync (avoids duplicate load with initialize() on app start) or when unchanged.
    final currentTopicIds = _topics.map((t) => t.id).toSet();
    if (_previousTopicIds != null && _previousTopicIds == currentTopicIds) {
      return;
    }
    final isFirstTopicSync = _previousTopicIds == null;
    _previousTopicIds = currentTopicIds;
    if (isFirstTopicSync) {
      return; // Let initialize() handle first load; avoid second generate-exercises on restart
    }
    // Only refresh Learn when this tab is current (avoids lessons/generate when user refreshed Topics tab)
    if (!widget.isCurrentTab) return;
    if (_controller.currentUser != null && !_controller.isLoading) {
      // Once the filter has the new decks.
      unawaited(loading.then((_) {
        if (mounted) unawaited(_handleRefresh());
      }));
    }
  }

  void _onLanguagesChanged() {
    unawaited(_loadLearningScriptsForFilter());
  }

  Future<void> _loadLearningScriptsForFilter() async {
    final learningLanguage = _controller.learningLanguage;
    if (learningLanguage == null || learningLanguage.isEmpty) {
      if (mounted) {
        _mutateState(() {
          _learningScriptOptions = [];
        });
      }
      return;
    }
    void show(List<Map<String, dynamic>> scripts) {
      if (!mounted || _controller.learningLanguage != learningLanguage) return;
      _mutateState(() => _learningScriptOptions = scripts);
      unawaited(_clampLearningScriptCodesAfterScriptsLoaded());
    }

    // Kept ones of any age will do until the API answers: the hub does not wait for it then.
    final cache = FilterSheetResourceCache.instance;
    final kept = await cache.readLanguageScriptsFromDisk(learningLanguage, ttl: null) ?? const [];
    if (kept.isNotEmpty) show(kept);
    final loading = cache
        .loadLanguageScripts(learningLanguage, online: _connectivityProviderRef.isOnline)
        .then(show);
    if (kept.isEmpty) await loading;
  }

  Future<void> _tryHandleSingleConceptLessonRequest() async {
    if (!widget.isCurrentTab) return;
    if (_isStartingSingleConceptLesson) return;
    if (widget.singleConceptLessonRequestId == null) return;
    if (widget.singleConceptLessonRequestKey ==
        _lastHandledSingleConceptLessonKey) {
      return;
    }

    _lastHandledSingleConceptLessonKey = widget.singleConceptLessonRequestKey;
    _isStartingSingleConceptLesson = true;
    widget.onSingleConceptLessonRequestConsumed?.call();

    final started = await _controller.generateSingleConceptLesson(
      conceptId: widget.singleConceptLessonRequestId!,
    );
    if (started) {
      _controller.startLesson();
    }
    _isStartingSingleConceptLesson = false;
  }

  Future<void> _loadTopics(
    TopicsProvider topicsProvider, {
    bool applyFilterPrefs = true,
  }) async {
    if (!mounted) return;
    _mutateState(() {});

    // Only apply "all topics" when provider has finished loading. Otherwise on
    // logout→login we'd see the first notify (loading=true, topics=old public list)
    // and set selection to public-only; then when the full list arrives we'd preserve that.
    if (topicsProvider.isLoading) return;

    if (_topics.isEmpty) return;

    final allTopicIds = _topics.map((t) => t.id).toSet();
    // Every public deck of the kind is in [_topics]; the filter's decks are the own,
    // followed and shared ones, so a deck just followed is new among those.
    final filterTopicIds = FilterSheetTopicOrder.visibleFilterTopicIds(
      _topics,
      userId: _controller.currentUser?.id,
    );
    final previouslyKnown = _knownTopicIds;
    _knownTopicIds = filterTopicIds;
    final sessionKey = _prefsSessionKey();

    if (_controller.selectedTopicIds.isEmpty) {
      if (applyFilterPrefs &&
          sessionKey != null &&
          _topicFilterPrefsAppliedKey != sessionKey) {
        await _ensureLearnFilterSheetPrefsApplied(
          validScriptCodes: _scriptCodesForPrefsClamp(),
        );
        if (!mounted) return;
        if (_controller.selectedTopicIds.isEmpty) {
          _controller.batchUpdateFilters(topicIds: allTopicIds);
          _topicFilterPrefsAppliedKey = sessionKey;
        }
        return;
      }
      // Empty selection after prefs were applied can mean "no topic" only.
      if (sessionKey != null && _topicFilterPrefsAppliedKey == sessionKey) {
        return;
      }
      if (!applyFilterPrefs) {
        // Language switch: leave selection empty until prefs apply after scripts.
        return;
      }
      _controller.batchUpdateFilters(topicIds: allTopicIds);
      return;
    }
    // A deck new since the last load (just followed, created or shared) is on,
    // also when only some decks are: following one is asking for its cards.
    if (previouslyKnown == null) return;
    final newTopics = filterTopicIds.difference(previouslyKnown);
    final currentSelected = _controller.selectedTopicIds;
    if (newTopics.isNotEmpty && !currentSelected.containsAll(newTopics)) {
      _controller.batchUpdateFilters(
          topicIds: currentSelected.union(newTopics));
    }
  }
}
