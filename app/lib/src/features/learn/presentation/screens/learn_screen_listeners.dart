part of 'learn_screen.dart';

/// Listener wiring for [_LearnScreenState].
///
/// Holds the auth/topics/languages provider callbacks (`_on…`) plus the
/// language-switch refresh orchestration they trigger. These all live as a
/// `part` so the State class stays focused on bootstrap and `build`.
extension _LearnScreenStateListeners on _LearnScreenState {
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

      await _controller.refreshUser();
      // Re-init after login / account switch when the controller has no workout yet
      // (auth clear drops prior-account concepts). Skip language-only changes:
      // [_runLanguageSwitchRefresh] owns that reload.
      final needsFreshSessionInit = transition.wasLoggedOut ||
          transition.userSwitched ||
          (_controller.concepts.isEmpty &&
              _controller.totalConceptsCount == 0);
      if (needsFreshSessionInit &&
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

      // When same user changes native/learning language (app bar or profile), reload learn filters,
      // Leitner, then background-prefetch workouts (see [_runLanguageSwitchRefresh]).
      // Run even when Learn tab is not visible; data will be ready when they open Learn.
      if (transition.sameUser && languagesChanged && mounted) {
        await _runLanguageSwitchRefresh(
          _languageSwitchCoordinator.beginSwitch(),
        );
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
      }
    }

    _previousUserId = currentUserId;
    _previousLangNative = currentUser?.langNative;
    _previousLangLearning = currentUser?.langLearning;
  }

  Future<void> _runLanguageSwitchRefresh(int switchToken) async {
    // Clear script selection when language changes to avoid stale codes from previous language.
    _controller.batchUpdateFilters(learningScriptCodes: <String>{});
    if (mounted) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      _mutateState(() {
        _isLanguageSwitchInProgress = true;
        _learnHubLessonActionsPending = true;
        _lockGrammarButtonVisibility = true;
        _frozenIsLoggedOut = !authProvider.isLoggedIn;
        _frozenCanShowGrammarButton =
            authProvider.isLoggedIn && widget.hasGrammarCatalogFeatures;
        _frozenErrorMessage = _controller.errorMessage;
        _frozenShowReportCard = _controller.showReportCard;
        _frozenIsLessonActive = _controller.isLessonActive;
        _frozenLearnStartSnapshot = LearnStartSnapshot.fromState(
          controller: _controller,
          leitnerDistribution: _leitnerDistribution,
          isLoadingLeitner: _isLoadingLeitner,
        );
        _isLoadingLeitner = true;
        // Keep _leitnerDistribution so the card stays the same until new data is loaded
        // Drop script rows from the previous learning language so prefs clamp / prefs apply
        // use options for the new language only.
        _learningScriptOptions = [];
      });
    }
    var didCompleteSwitchLoad = false;
    try {
      final topicsProvider =
          Provider.of<TopicsProvider>(context, listen: false);
      await _loadTopics(topicsProvider);
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) return;
      await _loadLearningScriptsForFilter();
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) return;
      // [_loadTopics] may have applied prefs while script rows were still empty; re-apply
      // now that [_learningScriptOptions] matches the new language so script selection is restored.
      _topicFilterPrefsAppliedKey = null;
      await _ensureLearnFilterSheetPrefsApplied(
        topicsProvider.topics,
        validScriptCodes: _scriptCodesForPrefsClamp(),
      );
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) return;
      await _loadLeitnerDistribution();
      if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) return;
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
        unawaited(_releaseGrammarButtonVisibilityLock(switchToken));
      }
    }
    if (didCompleteSwitchLoad &&
        mounted &&
        _languageSwitchCoordinator.isCurrent(switchToken)) {
      unawaited(_runWorkoutRefresh(LearnWorkoutRefreshTrigger.languageSwitch));
    }
  }

  Future<void> _releaseGrammarButtonVisibilityLock(int switchToken) async {
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!mounted || !_languageSwitchCoordinator.isCurrent(switchToken)) return;
    _mutateState(() {
      _lockGrammarButtonVisibility = false;
      _frozenCanShowGrammarButton = null;
    });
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
    widget.onSingleConceptLessonRequestConsumed?.call();

    final started = await _controller.generateSingleConceptLesson(
      conceptId: widget.singleConceptLessonRequestId!,
    );
    if (started) {
      _controller.startLesson();
    }
    _isStartingSingleConceptLesson = false;
  }

  Future<void> _loadTopics(TopicsProvider topicsProvider) async {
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
      if (sessionKey != null && _topicFilterPrefsAppliedKey != sessionKey) {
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
