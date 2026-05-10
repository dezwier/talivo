part of 'learn_screen.dart';

class _LearnScreenState extends State<LearnScreen> with WidgetsBindingObserver {
  late final LearnController _controller;
  late final UserCardsDataRefreshNotifier _userCardsDataRefreshNotifier;
  List<Topic> _topics = [];
  Map<String, dynamic> Function()? _getCurrentWidgetSettings;
  Set<int>? _previousTopicIds;

  // Leitner distribution state
  LeitnerDistribution? _leitnerDistribution;
  bool _isLoadingLeitner = false;

  /// When Leitner load completes while not mounted (e.g. after login on Profile), store result here so we show it instantly when user opens Learn tab.
  LeitnerDistribution? _pendingLeitnerDistribution;

  /// Set when load completed (success or error) while unmounted; in build we clear spinner and apply _pendingLeitnerDistribution if set.
  bool _leitnerLoadCompletedWhileUnmounted = false;
  bool _isInitializingController = false;
  bool _hasPerformedInitialLoad = false;
  bool _hasSignalledSplashReady = false;
  bool _isLanguageSwitchInProgress = false;

  /// True from language-switch until post-switch `_handleRefresh` completes; lesson scenario buttons stay off until then.
  bool _learnHubLessonActionsPending = false;
  int _activeLanguageSwitchToken = 0;
  _LearnStartSnapshot? _frozenLearnStartSnapshot;
  String? _frozenErrorMessage;
  bool? _frozenShowReportCard;
  bool? _frozenIsLessonActive;
  bool? _frozenIsLoggedOut;
  bool _lockGrammarButtonVisibility = false;
  bool? _frozenCanShowGrammarButton;
  _LearnStartSnapshot? _lessonStartSnapshotOverride;

  // Track previous user/languages to detect when learning language is changed in settings
  int? _previousUserId;
  String? _previousLangNative;
  String? _previousLangLearning;
  Timer? _searchLeitnerDebounceTimer;
  int _lastHandledSingleConceptLessonKey = -1;
  bool _isStartingSingleConceptLesson = false;
  List<Map<String, dynamic>> _learningScriptOptions = [];

  int _learnTutorialRunId = 0;

  final LearnFilterSheetPrefsStore _learnFilterSheetPrefsStore =
      LearnFilterSheetPrefsStore();

  /// `"$userId|$learningLanguageCode"` after local topic prefs were applied for this session.
  String? _topicFilterPrefsAppliedKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    final lessonCompletionNotifier =
        Provider.of<LessonCompletionNotifier>(context, listen: false);
    _controller = LearnController(
      authProvider,
      lessonCompletionNotifier: lessonCompletionNotifier,
    );
    _controller.addListener(_onControllerChanged);
    _userCardsDataRefreshNotifier =
        Provider.of<UserCardsDataRefreshNotifier>(context, listen: false);

    topicsProvider.addListener(_onTopicsChanged);
    languagesProvider.addListener(_onLanguagesChanged);
    authProvider.addListener(_onAuthChanged);
    _userCardsDataRefreshNotifier.addListener(_onUserCardsDataRefresh);

    final user = authProvider.currentUser;
    _previousUserId = user?.id;
    _previousLangNative = user?.langNative;
    _previousLangLearning = user?.langLearning;

    // Defer _loadTopics, _initializeController until tab is first shown (see build()).
    if (authProvider.isInitializing) {
      authProvider.addListener(_onAuthInitialized);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    authProvider.removeListener(_onAuthInitialized);
    authProvider.removeListener(_onAuthChanged);
    _userCardsDataRefreshNotifier.removeListener(_onUserCardsDataRefresh);
    topicsProvider.removeListener(_onTopicsChanged);
    languagesProvider.removeListener(_onLanguagesChanged);
    _controller.removeListener(_onControllerChanged);
    _searchLeitnerDebounceTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    if (!widget.isCurrentTab) return;
    if (!_hasPerformedInitialLoad) return;
    if (_controller.currentUser == null) return;
    if (_controller.isLessonActive) return;
    if (_isLanguageSwitchInProgress ||
        _learnHubLessonActionsPending ||
        _isInitializingController) {
      return;
    }
    unawaited(_handleRefresh());
  }

  /// Used by [learn_screen_leitner_extension] (extensions cannot call [setState]).
  void _mutateState(VoidCallback fn) => setState(fn);

  void _openGrammarCatalogDrawer() {
    widget.onOpenGrammarCatalog?.call();
  }

  Color _leitnerBinColor(int bin) {
    if (bin == 0) return const Color(0xFF6B8E5A);
    if (bin >= 10) return const Color.fromARGB(255, 243, 191, 19);
    return const Color.fromARGB(255, 95, 172, 202);
  }

  int _calculateLeitnerIntervalHours(int binNumber, int intervalStartHours) {
    if (binNumber <= 0) return intervalStartHours;
    if (binNumber == 1 || binNumber == 2) return intervalStartHours;
    int fibPrev = intervalStartHours;
    int fibCurr = intervalStartHours;
    for (int i = 3; i <= binNumber; i++) {
      final fibNext = fibPrev + fibCurr;
      fibPrev = fibCurr;
      fibCurr = fibNext;
    }
    return fibCurr;
  }

  String _formatIntervalForBin(BuildContext context, int hours) {
    final l10n = AppLocalizations.of(context)!;
    final parts = <String>[];
    final totalMonths = hours ~/ 720;
    final remainingAfterMonths = hours % 720;
    final totalWeeks = remainingAfterMonths ~/ 168;
    final remainingAfterWeeks = remainingAfterMonths % 168;
    final totalDays = remainingAfterWeeks ~/ 24;
    final remainingHours = remainingAfterWeeks % 24;
    if (totalMonths > 0) {
      parts.add(
          '$totalMonths ${totalMonths == 1 ? l10n.aboutTimeUnitMonth : l10n.aboutTimeUnitMonths}');
      if (parts.length < 2 && totalWeeks > 0) {
        parts.add(
            '$totalWeeks ${totalWeeks == 1 ? l10n.aboutTimeUnitWeek : l10n.aboutTimeUnitWeeks}');
      } else if (parts.length < 2 && totalDays > 0) {
        parts.add(
            '$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}');
      } else if (parts.length < 2 && remainingHours > 0) {
        parts.add(
            '$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
      }
    } else if (totalWeeks > 0) {
      parts.add(
          '$totalWeeks ${totalWeeks == 1 ? l10n.aboutTimeUnitWeek : l10n.aboutTimeUnitWeeks}');
      if (parts.length < 2 && totalDays > 0) {
        parts.add(
            '$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}');
      } else if (parts.length < 2 && remainingHours > 0) {
        parts.add(
            '$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
      }
    } else if (totalDays > 0) {
      parts.add(
          '$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}');
      if (parts.length < 2 && remainingHours > 0) {
        parts.add(
            '$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
      }
    } else {
      parts.add(
          '$hours ${hours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
    }
    return parts.take(2).join(' ');
  }

  void _openLeitnerBinDrawer(LeitnerBinData binData) {
    final currentUser = _controller.currentUser;
    if (currentUser == null) return;
    final l10n = AppLocalizations.of(context)!;
    final intervalStartHours = currentUser.leitnerIntervalStart;
    final intervalHours =
        _calculateLeitnerIntervalHours(binData.bin, intervalStartHours);
    final reviewTimeLabel = binData.bin == 0
        ? null
        : l10n.learnReviewInTime(_formatIntervalForBin(context, intervalHours));
    final drawerTitle = binData.bin == 0
        ? l10n.learnBinWithNewCards
        : l10n.aboutBinLabel(binData.bin.toString());
    showDictionaryCardsDrawer(
      context: context,
      currentUser: currentUser,
      title: drawerTitle,
      totalItemsLabel: binData.count,
      titleDotColor: _leitnerBinColor(binData.bin),
      subtitle: reviewTimeLabel,
      dictionaryUserId: currentUser.id,
      topicIds: _controller.getEffectiveTopicIds() ?? const <int>[],
      includeWithoutTopic: _controller.showLemmasWithoutTopic,
      leitnerBins: '${binData.bin}',
      learningStatus: _controller.getEffectiveLearningStatus(),
      search: _controller.searchQuery.trim().isEmpty
          ? null
          : _controller.searchQuery.trim(),
      hasImages: _controller.getEffectiveHasImages(),
      hasAudio: _controller.getEffectiveHasAudio(),
      isComplete: _controller.getEffectiveIsComplete(),
      canEditCards: false,
      emptyTitle: l10n.learnBinDrawerEmptyTitle,
      emptyHint: l10n.learnBinDrawerEmptyHint,
    );
  }

  void _onAuthInitialized() {
    if (!_hasPerformedInitialLoad) return;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (!authProvider.isInitializing) {
      authProvider.removeListener(_onAuthInitialized);
      _initializeController();
    }
  }

  void _onAuthChanged() async {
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
      // Only init when we have no lesson data yet (avoids 2nd/3rd init when auth notifies again on restart).
      // Skip when languages changed: [_runLanguageSwitchRefresh] reloads everything (avoids racing duplicate inits).
      if (_controller.concepts.isEmpty &&
          _controller.totalConceptsCount == 0 &&
          !languagesChanged) {
        _initializeController();
      }

      // When same user changes native/learning language (app bar or profile), full refresh so counters + lessons match.
      // Run even when Learn tab is not visible; data will be ready when they open Learn.
      if (transition.sameUser && languagesChanged && mounted) {
        await _runLanguageSwitchRefresh(++_activeLanguageSwitchToken);
      }
    } else {
      // User logged out - clear Leitner distribution and allow re-init on next login
      _topicFilterPrefsAppliedKey = null;
      if (mounted) {
        setState(() {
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
      setState(() {
        _isLanguageSwitchInProgress = true;
        _learnHubLessonActionsPending = true;
        _lockGrammarButtonVisibility = true;
        _frozenIsLoggedOut = !authProvider.isLoggedIn;
        _frozenCanShowGrammarButton =
            authProvider.isLoggedIn && widget.onOpenGrammarCatalog != null;
        _frozenErrorMessage = _controller.errorMessage;
        _frozenShowReportCard = _controller.showReportCard;
        _frozenIsLessonActive = _controller.isLessonActive;
        _frozenLearnStartSnapshot = _LearnStartSnapshot.fromState(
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
    var scheduledPostSwitchRefresh = false;
    try {
      final topicsProvider =
          Provider.of<TopicsProvider>(context, listen: false);
      await _loadTopics(topicsProvider);
      if (!mounted || switchToken != _activeLanguageSwitchToken) return;
      await _loadLearningScriptsForFilter();
      if (!mounted || switchToken != _activeLanguageSwitchToken) return;
      // [_loadTopics] may have applied prefs while script rows were still empty; re-apply
      // now that [_learningScriptOptions] matches the new language so script selection is restored.
      _topicFilterPrefsAppliedKey = null;
      await _ensureLearnFilterSheetPrefsApplied(
        topicsProvider.topics,
        validScriptCodes: _scriptCodesForPrefsClamp(),
      );
      if (!mounted || switchToken != _activeLanguageSwitchToken) return;
      // Keep language-switch lock scoped to state reconfiguration only.
      // Full lesson refresh can be expensive for some languages (exercise generation),
      // so run it after unlock to avoid blocking "start lesson" interactions.
      scheduledPostSwitchRefresh = true;
      unawaited(_refreshAfterLanguageSwitchUnlock(switchToken));
      await _waitForNextFrame();
    } finally {
      if (mounted && switchToken == _activeLanguageSwitchToken) {
        setState(() {
          _isLanguageSwitchInProgress = false;
          _frozenLearnStartSnapshot = null;
          _frozenErrorMessage = null;
          _frozenShowReportCard = null;
          _frozenIsLessonActive = null;
          _frozenIsLoggedOut = null;
          if (!scheduledPostSwitchRefresh) {
            _learnHubLessonActionsPending = false;
          }
        });
        unawaited(_releaseGrammarButtonVisibilityLock(switchToken));
      }
    }
  }

  Future<void> _refreshAfterLanguageSwitchUnlock(int switchToken) async {
    try {
      if (!mounted || switchToken != _activeLanguageSwitchToken) return;
      await _handleRefresh();
    } finally {
      if (mounted && switchToken == _activeLanguageSwitchToken) {
        setState(() => _learnHubLessonActionsPending = false);
      }
    }
  }

  Future<void> _releaseGrammarButtonVisibilityLock(int switchToken) async {
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!mounted || switchToken != _activeLanguageSwitchToken) return;
    setState(() {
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

  Future<void> _tryHandleSingleConceptLessonRequest() async {
    if (!widget.isCurrentTab) return;
    if (_isStartingSingleConceptLesson) return;
    if (widget.singleConceptLessonRequestId == null) return;
    if (widget.singleConceptLessonRequestKey ==
        _lastHandledSingleConceptLessonKey) return;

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

  Future<void> _handleRefresh() async {
    if (_lessonStartSnapshotOverride != null && mounted) {
      setState(() => _lessonStartSnapshotOverride = null);
    }
    // Get current widget settings if available, otherwise use controller's current state
    // Refresh uses current filter state (including Leitner bins and learning status)
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }
    // Also refresh Leitner distribution when refreshing (with current filters)
    await _loadLeitnerDistribution();
  }

  Future<void> _handleConfigUpdated() async {
    if (_lessonStartSnapshotOverride != null && mounted) {
      setState(() => _lessonStartSnapshotOverride = null);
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
      setState(() {});
    }
  }

  Future<void> _loadTopics(TopicsProvider topicsProvider) async {
    if (!mounted) return;
    setState(() {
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
    if (isFirstTopicSync)
      return; // Let initialize() handle first load; avoid second generate-exercises on restart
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
        setState(() {
          _learningScriptOptions = [];
        });
      }
      return;
    }
    final scripts =
        await LearnService.getLanguageScripts(languageCode: learningLanguage);
    if (!mounted) return;
    setState(() {
      _learningScriptOptions = scripts;
    });
    unawaited(_clampLearningScriptCodesAfterScriptsLoaded());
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

  void _showDismissConfirmation() async {
    final hasProgress = _controller.exercisePerformances.isNotEmpty;

    if (!hasProgress) {
      // No progress to save, just dismiss
      await _controller.dismissLesson();
      if (mounted) {
        setState(() {
          // Keep start-screen counters/buttons stable after dismissing a lesson.
          _lessonStartSnapshotOverride ??= _LearnStartSnapshot.fromState(
            controller: _controller,
            leitnerDistribution: _leitnerDistribution,
            isLoadingLeitner: _isLoadingLeitner,
          );
        });
      }
      return;
    }

    final result = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Row(
            children: [
              Icon(
                Icons.warning_rounded,
                color: Theme.of(context).colorScheme.error,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Leave Lesson?',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
            ],
          ),
          content: Text(
            'You have completed some exercises. Do you want to save your progress?',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                'Discard',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
              ),
              child: const Text('Save Progress'),
            ),
          ],
        );
      },
    );

    if (result != null) {
      if (result == true) {
        // Save progress
        await _controller.dismissLesson(saveProgress: true);
        await _refreshAfterLessonSync();
      } else {
        // Discard progress
        await _controller.dismissLesson(saveProgress: false);
        if (mounted) {
          setState(() {
            _lessonStartSnapshotOverride ??= _LearnStartSnapshot.fromState(
              controller: _controller,
              leitnerDistribution: _leitnerDistribution,
              isLoadingLeitner: _isLoadingLeitner,
            );
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isCurrentTab && widget.singleConceptLessonRequestId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _tryHandleSingleConceptLessonRequest();
        }
      });
    }
    // Apply Leitner result that loaded in background (e.g. after login on Profile) so chart appears instantly
    if (widget.isCurrentTab && _leitnerLoadCompletedWhileUnmounted) {
      _leitnerLoadCompletedWhileUnmounted = false;
      final pending = _pendingLeitnerDistribution;
      _pendingLeitnerDistribution = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            if (pending != null) _leitnerDistribution = pending;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
        }
      });
    }
    if ((widget.isCurrentTab || widget.forceInitialLoad) &&
        !_hasPerformedInitialLoad) {
      _hasPerformedInitialLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        await _loadTopics(topicsProvider);
        if (!mounted) return;
        // Wait so [_loadTopics] can apply filter prefs once topics are loaded (not still spinning).
        await topicsProvider.whenFirstLoadCompleted
            .timeout(const Duration(seconds: 15), onTimeout: () {});
        if (!mounted) return;
        await _loadTopics(topicsProvider);
        if (!mounted) return;
        if (!authProvider.isInitializing) {
          _initializeController();
        }
      });
    }
    // When user opens Learn tab with no Leitner data (e.g. after login on Profile), start load so chart shows
    if (widget.isCurrentTab &&
        _controller.currentUser != null &&
        _controller.learningLanguage != null &&
        _controller.learningLanguage!.isNotEmpty &&
        _leitnerDistribution == null &&
        !_isLoadingLeitner) {
      setState(() => _isLoadingLeitner = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadLeitnerDistribution();
      });
    }
    final authProvider = Provider.of<AuthProvider>(context);
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    final isLoggedOut = !authProvider.isLoggedIn;

    return Scaffold(
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final l10n = AppLocalizations.of(context)!;
          final freezeUi = _isLanguageSwitchInProgress;
          final showLearnHubProgress =
              _isLanguageSwitchInProgress || _learnHubLessonActionsPending;
          final lessonActionsLocked = _learnHubLessonActionsPending;
          final effectiveIsLoggedOut =
              freezeUi ? (_frozenIsLoggedOut ?? isLoggedOut) : isLoggedOut;
          final effectiveErrorMessage =
              freezeUi ? _frozenErrorMessage : _controller.errorMessage;
          final effectiveShowReportCard = freezeUi
              ? (_frozenShowReportCard ?? false)
              : _controller.showReportCard;
          final effectiveIsLessonActive = freezeUi
              ? (_frozenIsLessonActive ?? false)
              : _controller.isLessonActive;
          final canShowGrammarButton = _lockGrammarButtonVisibility
              ? (_frozenCanShowGrammarButton ?? false)
              : (!effectiveIsLoggedOut && widget.onOpenGrammarCatalog != null);
          final frozenStart = freezeUi ? _frozenLearnStartSnapshot : null;
          final lessonStartOverride = (!freezeUi &&
                  !effectiveShowReportCard &&
                  !effectiveIsLessonActive)
              ? _lessonStartSnapshotOverride
              : null;
          final effectiveStartSnapshot = lessonStartOverride ?? frozenStart;

          // =========================
          // Main learn hub content
          // =========================
          Widget cardsTab;

          // When logged out, skip error state and show layout with empty data.
          // When logged in, show error state if there's an error.
          if (effectiveErrorMessage != null && !effectiveIsLoggedOut) {
            cardsTab = AppRefreshIndicator(
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.7,
                    child: !isOnline
                        ? OfflinePlaceholderCard(
                            title: l10n.offlinePlaceholderTitle,
                            message: l10n.offlineReconnectAndRetry,
                            onRetry: _handleRefresh,
                            retryLabel: l10n.commonRetry,
                          )
                        : Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.error_outline,
                                    size: 48,
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    effectiveErrorMessage,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error,
                                        ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            );
          } else if (effectiveShowReportCard) {
            // Show report card if lesson finished.
            cardsTab = LessonReportCardWidget(
              performances: _controller.exercisePerformances,
              exercises: _controller.exercises,
              nativeLanguageCode: _controller.nativeLanguage,
              learningLanguageCode: _controller.learningLanguage,
              onDone: () async {
                await _handleReportCardDone();
              },
            );
          } else if (effectiveIsLessonActive) {
            // Show exercise carousel if lesson is active.
            cardsTab = ExerciseCarouselWidget(
              exercises: _controller.exercises,
              currentIndex: _controller.currentLessonIndex,
              nativeLanguage: _controller.nativeLanguage,
              learningLanguage: _controller.learningLanguage,
              lessonScenario: _controller.activeLessonScenario,
              lessonScenarioLabel: _controller.activeLessonScenarioLabel,
              onPrevious: _controller.previousCard,
              onNext: _controller.nextCard,
              onFinish: _handleFinishLesson,
              onDismiss: _showDismissConfirmation,
              onExerciseStart: _controller.startExerciseTracking,
              onExerciseComplete: _controller.completeExerciseTracking,
              onDiscoveryAudioBackfilled: ({
                required int lemmaId,
                required String audioPath,
              }) async {
                _controller.backfillLemmaAudioInLesson(
                  lemmaId: lemmaId,
                  audioPath: audioPath,
                );
              },
            );
          } else {
            // Show start screen if lesson is not active.
            // When logged out, show dummy chart data.
            LeitnerDistribution? displayLeitnerDistribution;
            if (effectiveIsLoggedOut) {
              // Dummy data: New 20, bins 1–9: 5, 4, 3, 2, 3, 3, 4, 7, 9 (bin 8=7, bin 9=9), graduated 25
              const dummyBinCounts1to9 = [5, 4, 3, 2, 3, 3, 4, 7, 9];
              final dummyBins = <LeitnerBinData>[
                for (int i = 0; i < dummyBinCounts1to9.length; i++)
                  LeitnerBinData(
                    bin: i + 1,
                    count: dummyBinCounts1to9[i],
                    countDue: 0,
                    countNotDue: dummyBinCounts1to9[i],
                  ),
                LeitnerBinData(
                  bin: 10,
                  count: 25,
                  countDue: 0,
                  countNotDue: 25,
                ), // graduated
              ];
              displayLeitnerDistribution = LeitnerDistribution(
                languageCode: '',
                distribution: dummyBins,
                newConceptsCount: 20,
              );
            } else {
              displayLeitnerDistribution =
                  frozenStart?.leitnerDistribution ?? _leitnerDistribution;
            }

            cardsTab = AppRefreshIndicator(
              onRefresh: _handleRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  LessonStartWidget(
                    showReadyToLearnHeader: true,
                    tutorialRunId: _learnTutorialRunId,
                    cardCount: effectiveStartSnapshot?.cardCount ??
                        _controller.concepts.length,
                    totalConceptsCount:
                        effectiveStartSnapshot?.totalConceptsCount ??
                            _controller.totalConceptsCount,
                    filteredConceptsCount:
                        effectiveStartSnapshot?.filteredConceptsCount ??
                            _controller.filteredConceptsCount,
                    conceptsWithBothLanguagesCount: effectiveIsLoggedOut
                        ? 85
                        : (effectiveStartSnapshot
                                ?.conceptsWithBothLanguagesCount ??
                            _controller
                                .conceptsWithBothLanguagesCount), // dummy sum when logged out
                    conceptsWithoutCardsCount:
                        effectiveStartSnapshot?.conceptsWithoutCardsCount ??
                            _controller.conceptsWithoutCardsCount,
                    dueCardsCount: effectiveStartSnapshot?.dueCardsCount ??
                        _controller.dueCardsCount,
                    cardsToLearn: effectiveStartSnapshot?.cardsToLearn ??
                        _controller.cardsToLearn,
                    cardMode: effectiveStartSnapshot?.cardMode ??
                        _controller.cardMode,
                    onCardsToLearnChanged: _controller.setCardsToLearn,
                    onFilterPressed: !effectiveIsLoggedOut && !freezeUi
                        ? () => _showLearnFilterSheet()
                        : null,
                    onLeitnerBinTap: !effectiveIsLoggedOut && !freezeUi
                        ? _openLeitnerBinDrawer
                        : null,
                    onGrammarPressed:
                        canShowGrammarButton ? _openGrammarCatalogDrawer : null,
                    onSettingsChanged: effectiveIsLoggedOut
                        ? null
                        : (cardsToLearn, cardMode) async {
                            await _controller.refresh(
                              cardsToLearn: cardsToLearn,
                              cardMode: cardMode,
                            );
                          },
                    onGenerateAndStartLesson:
                        effectiveIsLoggedOut || lessonActionsLocked
                            ? null
                            : (cardsToLearn, cardMode) async {
                                if (mounted) {
                                  setState(() {
                                    _lessonStartSnapshotOverride ??=
                                        _LearnStartSnapshot.fromState(
                                      controller: _controller,
                                      leitnerDistribution: _leitnerDistribution,
                                      isLoadingLeitner: _isLoadingLeitner,
                                    );
                                  });
                                }
                                await _controller.generateWorkout(
                                  cardsToLearn: cardsToLearn,
                                  cardMode: cardMode,
                                );
                                _controller.startLesson();
                              },
                    onGetCurrentSettingsReady: (getCurrentSettings) {
                      _getCurrentWidgetSettings = getCurrentSettings;
                    },
                    leitnerDistribution: displayLeitnerDistribution,
                    userId: _controller.currentUser?.id,
                    onNavigateToProfile: widget.onNavigateToProfile,
                    onRefreshLeitner: effectiveIsLoggedOut
                        ? null
                        : () => _loadLeitnerDistribution(),
                    isLoadingLeitner: effectiveIsLoggedOut
                        ? false
                        : (frozenStart?.isLoadingLeitner ?? _isLoadingLeitner),
                    intervalStartHours:
                        _controller.currentUser?.leitnerIntervalStart ?? 23,
                    onConfigUpdated:
                        effectiveIsLoggedOut ? null : _handleConfigUpdated,
                    isOnline: isOnline,
                  ),
                ],
              ),
            );
          }

          return Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ScreenHeader(
                    title: l10n.navLearn,
                    description: l10n.learnScreenDescription,
                    icon: Icons.school_rounded,
                  ),
                  Expanded(child: cardsTab),
                ],
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: showLearnHubProgress ? 1 : 0,
                    duration: const Duration(milliseconds: 120),
                    child: const SafeArea(
                      bottom: false,
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  ),
                ),
              ),
              if (_isLanguageSwitchInProgress)
                const Positioned.fill(
                  child: AbsorbPointer(
                    absorbing: true,
                    child: SizedBox.expand(),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _LearnStartSnapshot {
  final int cardCount;
  final int totalConceptsCount;
  final int filteredConceptsCount;
  final int conceptsWithBothLanguagesCount;
  final int conceptsWithoutCardsCount;
  final int dueCardsCount;
  final int cardsToLearn;
  final String cardMode;
  final LeitnerDistribution? leitnerDistribution;
  final bool isLoadingLeitner;

  const _LearnStartSnapshot({
    required this.cardCount,
    required this.totalConceptsCount,
    required this.filteredConceptsCount,
    required this.conceptsWithBothLanguagesCount,
    required this.conceptsWithoutCardsCount,
    required this.dueCardsCount,
    required this.cardsToLearn,
    required this.cardMode,
    required this.leitnerDistribution,
    required this.isLoadingLeitner,
  });

  factory _LearnStartSnapshot.fromState({
    required LearnController controller,
    required LeitnerDistribution? leitnerDistribution,
    required bool isLoadingLeitner,
  }) {
    return _LearnStartSnapshot(
      cardCount: controller.concepts.length,
      totalConceptsCount: controller.totalConceptsCount,
      filteredConceptsCount: controller.filteredConceptsCount,
      conceptsWithBothLanguagesCount: controller.conceptsWithBothLanguagesCount,
      conceptsWithoutCardsCount: controller.conceptsWithoutCardsCount,
      dueCardsCount: controller.dueCardsCount,
      cardsToLearn: controller.cardsToLearn,
      cardMode: controller.cardMode,
      leitnerDistribution: leitnerDistribution,
      isLoadingLeitner: isLoadingLeitner,
    );
  }
}
