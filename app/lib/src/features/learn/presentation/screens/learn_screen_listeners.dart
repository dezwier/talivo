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
      authProvider.removeListener(_onAuthInitialized);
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
      _frozenErrorMessage = _controller.errorMessage;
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
        topicsProvider.topics,
        validScriptCodes: _scriptCodesForPrefsClamp(),
      );
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) {
        return;
      }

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
      unawaited(_runWorkoutRefresh(LearnWorkoutRefreshTrigger.languageSwitch));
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
    unawaited(_loadTopics(topicsProvider));
    // Only refresh when the set of available topic IDs actually changed (e.g. new topic followed),
    // not on first sync (avoids duplicate load with initialize() on app start) or when unchanged.
    final currentTopicIds = topicsProvider.topics.map((t) => t.id).toSet();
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
      unawaited(_handleRefresh());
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
    final scripts =
        await LearnService.getLanguageScripts(languageCode: learningLanguage);
    if (!mounted) return;
    _mutateState(() {
      _learningScriptOptions = scripts;
    });
    unawaited(_clampLearningScriptCodesAfterScriptsLoaded());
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
    final conceptId = widget.singleConceptLessonRequestId!;
    widget.onSingleConceptLessonRequestConsumed?.call();

    try {
      // Done on the report card refreshes the hub in the background and then
      // clears the displayed workout. Wait that out before loading this lesson,
      // or the clear drops the new cards and any answers already given.
      final pendingPostLessonSync = _postLessonSyncInFlight;
      if (pendingPostLessonSync != null) {
        await pendingPostLessonSync;
      }
      if (!mounted) return;
      await _controller.waitForWorkoutPrefetch();
      if (!mounted) return;

      final started = await _controller.generateSingleConceptLesson(
        conceptId: conceptId,
      );
      if (started) {
        _controller.startLesson();
      }
    } finally {
      _isStartingSingleConceptLesson = false;
    }
  }

  Future<void> _loadTopics(
    TopicsProvider topicsProvider, {
    bool applyFilterPrefs = true,
  }) async {
    if (!mounted) return;
    _mutateState(() {
      _topics = topicsProvider.topics;
    });

    // Only apply "all topics" when provider has finished loading. Otherwise on
    // logout→login we'd see the first notify (loading=true, topics=old public list)
    // and set selection to public-only; then when the full list arrives we'd preserve that.
    if (topicsProvider.isLoading) return;

    if (_topics.isEmpty) return;

    final allTopicIds = _topics.map((t) => t.id).toSet();
    final sessionKey = _prefsSessionKey();

    if (_controller.selectedTopicIds.isEmpty) {
      if (applyFilterPrefs &&
          sessionKey != null &&
          _topicFilterPrefsAppliedKey != sessionKey) {
        await _ensureLearnFilterSheetPrefsApplied(
          _topics,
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
    // Add any new topics if user currently has "all" selected (so new topics stay enabled)
    final currentSelected = _controller.selectedTopicIds;
    final allCurrentlySelected = currentSelected.length >= allTopicIds.length &&
        allTopicIds.every((id) => currentSelected.contains(id));
    if (allCurrentlySelected) {
      final newTopics = allTopicIds.difference(currentSelected);
      if (newTopics.isNotEmpty) {
        _controller.batchUpdateFilters(
            topicIds: currentSelected.union(newTopics));
      }
    }
  }
}
