part of 'learn_screen.dart';

class _LearnScreenState extends State<LearnScreen> {
  late final LearnController _controller;
  List<Topic> _topics = [];
  bool _isLoadingTopics = false;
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
  List<Language> _languages = [];
  bool _hasPerformedInitialLoad = false;
  bool _hasSignalledSplashReady = false;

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

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    _controller = LearnController(authProvider);
    _controller.addListener(_onControllerChanged);

    topicsProvider.addListener(_onTopicsChanged);
    languagesProvider.addListener(_onLanguagesChanged);
    authProvider.addListener(_onAuthChanged);
    UserCardsDataRefreshNotifier().addListener(_onUserCardsDataRefresh);

    final user = authProvider.currentUser;
    _previousUserId = user?.id;
    _previousLangNative = user?.langNative;
    _previousLangLearning = user?.langLearning;

    // Defer _loadTopics, _loadLanguages, _initializeController until tab is first shown (see build()).
    if (authProvider.isInitializing) {
      authProvider.addListener(_onAuthInitialized);
    }
  }

  @override
  void dispose() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    authProvider.removeListener(_onAuthInitialized);
    authProvider.removeListener(_onAuthChanged);
    UserCardsDataRefreshNotifier().removeListener(_onUserCardsDataRefresh);
    topicsProvider.removeListener(_onTopicsChanged);
    languagesProvider.removeListener(_onLanguagesChanged);
    _controller.removeListener(_onControllerChanged);
    _searchLeitnerDebounceTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onUserCardsDataRefresh() {
    if (!mounted) return;
    if (_controller.currentUser == null) return;
    unawaited(_handleRefresh());
  }

  /// Used by [learn_screen_leitner_extension] (extensions cannot call [setState]).
  void _mutateState(VoidCallback fn) => setState(fn);

  void _openGrammarCatalogDrawer() {
    widget.onOpenGrammarCatalog?.call();
  }

  void _onAuthInitialized() {
    if (!_hasPerformedInitialLoad) return;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (!authProvider.isInitializing) {
      authProvider.removeListener(_onAuthInitialized);
      _initializeController();
    }
  }

  /// Call when initial load (controller + Leitner) is done so splash can dismiss. Only signals once per cold start.
  void _maybeSignalInitialPageReady() {
    if (_hasSignalledSplashReady || !mounted) return;
    if (!widget.isCurrentTab || _controller.currentUser == null) return;
    if (_isInitializingController || _isLoadingLeitner) return;
    _hasSignalledSplashReady = true;
    Provider.of<SplashHoldProvider>(context, listen: false)
        .setInitialPageReady(true);
  }

  void _onAuthChanged() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    final currentUserId = currentUser?.id;

    if (authProvider.isLoggedIn) {
      await _controller.refreshUser();
      // Only init when we have no lesson data yet (avoids 2nd/3rd init when auth notifies again on restart)
      if (_controller.concepts.isEmpty && _controller.totalConceptsCount == 0) {
        _initializeController();
      }

      // When same user changes native/learning language in settings, full refresh so Leitner + counters update.
      // Run even when Learn tab is not visible (user changed language from Profile); data will be ready when they open Learn.
      final sameUser =
          currentUserId != null && currentUserId == _previousUserId;
      final languagesChanged = sameUser &&
          (currentUser?.langNative != _previousLangNative ||
              currentUser?.langLearning != _previousLangLearning);
      if (sameUser && languagesChanged && mounted) {
        setState(() {
          _isLoadingLeitner = true;
          // Keep _leitnerDistribution so the card stays the same until new data is loaded
        });
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await _loadTopics(topicsProvider);
        if (mounted) {
          await _ensureLearnFilterSheetPrefsApplied(
            topicsProvider.topics,
            validScriptCodes: _scriptCodesForPrefsClamp(),
          );
        }
        await _handleRefresh();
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

  void _initializeController() {
    if (_isInitializingController) return;
    _isInitializingController = true;

    final user = _controller.currentUser;
    final learningLanguage = _controller.learningLanguage;
    final shouldLoadLeitner =
        user != null && learningLanguage != null && learningLanguage.isNotEmpty;
    if (shouldLoadLeitner && mounted && widget.isCurrentTab) {
      setState(() {
        _isLoadingLeitner = true;
      });
      _loadLeitnerDistribution();
    }
    _controller.initialize().whenComplete(() {
      unawaited(_loadLearningScriptsForFilter());
      if (mounted) {
        setState(() {
          _isInitializingController = false;
        });
        _maybeSignalInitialPageReady();
      }
    });
  }

  Future<void> _handleRefresh() async {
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
      setState(() {});
    }
  }

  String? _prefsSessionKey() {
    final u = _controller.currentUser?.id;
    final lang = _controller.learningLanguage;
    if (u == null || lang == null || lang.isEmpty) return null;
    return '$u|$lang';
  }

  Set<String>? _scriptCodesForPrefsClamp() {
    final codes = _learningScriptOptions
        .map((r) => (r['script_code'] as String?)?.toLowerCase() ?? '')
        .where((c) => c.isNotEmpty)
        .toSet();
    if (codes.length < 2) return null;
    return codes;
  }

  /// Restores Learn filter sheet prefs from local storage for the current user and learning language.
  Future<void> _ensureLearnFilterSheetPrefsApplied(
    List<Topic> topics, {
    Set<String>? validScriptCodes,
  }) async {
    final sessionKey = _prefsSessionKey();
    if (sessionKey == null) return;
    if (_topicFilterPrefsAppliedKey == sessionKey) return;

    final allTopicIds = topics.map((t) => t.id).toSet();
    if (allTopicIds.isEmpty) {
      _topicFilterPrefsAppliedKey = sessionKey;
      return;
    }

    final user = _controller.currentUser;
    final lang = _controller.learningLanguage;
    if (user == null || lang == null || lang.isEmpty) return;

    final prefs = await _learnFilterSheetPrefsStore.load(user.id, lang);
    if (!mounted) return;
    if (_prefsSessionKey() != sessionKey) return;

    if (prefs == null) {
      _controller.batchUpdateFilters(topicIds: allTopicIds);
      _topicFilterPrefsAppliedKey = sessionKey;
      if (mounted) setState(() {});
      return;
    }

    final Set<int> topicIdsToApply;
    if (prefs.topicMode == LearnTopicFilterMode.all) {
      topicIdsToApply = allTopicIds;
    } else {
      final intersect = prefs.topicIds.intersection(allTopicIds);
      topicIdsToApply = intersect.isEmpty ? allTopicIds : intersect;
    }

    var scriptCodes = Set<String>.from(prefs.learningScriptCodes);
    if (validScriptCodes != null &&
        validScriptCodes.isNotEmpty &&
        scriptCodes.isNotEmpty) {
      scriptCodes = scriptCodes.intersection(validScriptCodes);
    }

    _controller.batchUpdateFilters(
      topicIds: topicIdsToApply,
      showLemmasWithoutTopic: prefs.includeWithoutTopic,
      hasImages: prefs.hasImages,
      hasNoImages: prefs.hasNoImages,
      hasAudio: prefs.hasAudio,
      hasNoAudio: prefs.hasNoAudio,
      isComplete: prefs.isComplete,
      isIncomplete: prefs.isIncomplete,
      leitnerBins: prefs.leitnerBins,
      learningStatus: prefs.learningStatus,
      learningScriptCodes: scriptCodes,
    );
    _topicFilterPrefsAppliedKey = sessionKey;
    if (mounted) setState(() {});
  }

  Future<void> _clampLearningScriptCodesAfterScriptsLoaded() async {
    final key = _prefsSessionKey();
    if (key == null || _topicFilterPrefsAppliedKey != key) return;
    if (_learningScriptOptions.length < 2) return;
    final allowed = _scriptCodesForPrefsClamp();
    if (allowed == null || allowed.isEmpty) return;
    final cur = _controller.selectedLearningScriptCodes;
    if (cur.isEmpty) return;
    final next = cur.intersection(allowed);
    if (next.length == cur.length) return;
    _controller.batchUpdateFilters(
      learningScriptCodes: next.isEmpty ? <String>{} : next,
    );
    if (mounted && _controller.currentUser != null) {
      await _loadLeitnerDistribution();
    }
  }

  Future<void> _loadTopics(TopicsProvider topicsProvider) async {
    if (!mounted) return;
    setState(() {
      _isLoadingTopics = topicsProvider.isLoading;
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

  void _loadLanguages(LanguagesProvider languagesProvider) {
    if (mounted) {
      setState(() {
        _languages = languagesProvider.languages;
      });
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
      if (_controller.concepts.isNotEmpty ||
          _controller.totalConceptsCount > 0) {
        _controller.refresh();
      }
    }
  }

  void _onLanguagesChanged() {
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    _loadLanguages(languagesProvider);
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

  String? _learningStatusParamForPreview(Set<String> selected) {
    const allStatuses = {'new', 'due', 'practiced', 'graduated'};
    if (selected.isEmpty) return null;
    if (selected.length == allStatuses.length &&
        selected.containsAll(allStatuses) &&
        allStatuses.containsAll(selected)) {
      return null;
    }
    return (selected.toList()..sort()).join(',');
  }

  Future<({int filtered, int total})?> _fetchLearnCountPreview(
    PendingFilterSnapshot p,
  ) async {
    final user = _controller.currentUser;
    final learningLanguage = _controller.learningLanguage;
    if (user == null || learningLanguage == null || learningLanguage.isEmpty) {
      return null;
    }

    final topicIds = p.topicIds.isEmpty ? null : p.topicIds.toList();
    final learningStatus = _learningStatusParamForPreview(p.learningStatus);
    final search = _controller.searchQuery.trim().isNotEmpty
        ? _controller.searchQuery.trim()
        : null;

    try {
      final cardsResult = await LearnService.getNewCards(
        userId: user.id,
        language: learningLanguage,
        nativeLanguage: user.langNative,
        maxN: 1,
        search: search,
        topicIds: topicIds,
        includeWithoutTopic: p.showLemmasWithoutTopic,
        hasImages: _controller.getEffectiveHasImages(),
        hasAudio: _controller.getEffectiveHasAudio(),
        isComplete: _controller.getEffectiveIsComplete(),
        leitnerBins: _controller.getEffectiveLeitnerBinsForUser(),
        learningStatus: learningStatus,
        learningScriptCodes: _controller.getEffectiveLearningScriptCodes(),
        cardMode: 'auto',
        includeWithUserLemma: true,
        includeWithoutUserLemma: false,
      );

      if (cardsResult['success'] != true) return null;
      final filtered = cardsResult['filtered_concepts_count'] as int? ?? 0;
      final total = cardsResult['total_concepts_count'] as int? ?? 0;
      return (filtered: filtered, total: total);
    } catch (_) {
      return null;
    }
  }

  Future<void> _showFilterSheet() async {
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);

    // When logged in, force a full refresh so we have own + public + borrowed topics.
    // Otherwise we may still have the pre-login public-only list and only those would be enabled.
    if (_controller.currentUser != null) {
      await topicsProvider.refresh();
      if (!mounted) return;
    }

    await _loadTopics(topicsProvider);
    if (!mounted) return;
    final currentTopics = topicsProvider.topics;
    Map<int, int>? topicCounts;
    final currentUserId = _controller.currentUser?.id;
    final topicUserPairs = currentTopics
        .map((topic) => MapEntry(topic.id, currentUserId))
        .toList();
    if (topicUserPairs.isNotEmpty) {
      final languagesToShow = <String>[];
      if (_controller.nativeLanguage != null &&
          _controller.nativeLanguage!.isNotEmpty) {
        languagesToShow.add(_controller.nativeLanguage!);
      }
      if (_controller.learningLanguage != null &&
          _controller.learningLanguage!.isNotEmpty &&
          _controller.learningLanguage != _controller.nativeLanguage) {
        languagesToShow.add(_controller.learningLanguage!);
      }
      if (languagesToShow.isEmpty) {
        languagesToShow.add('en');
      }
      final countsResult = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: languagesToShow,
      );
      final counts = countsResult?['counts'] as Map<String, int>?;
      if (counts != null) {
        topicCounts = Map<int, int>.fromEntries(
          counts.entries
              .map((entry) => MapEntry(int.parse(entry.key), entry.value)),
        );
      }
    }

    await _loadLearningScriptsForFilter();
    if (!mounted) return;
    final allScriptCodes = _learningScriptOptions
        .map((row) => (row['script_code'] as String?)?.toLowerCase() ?? '')
        .where((code) => code.isNotEmpty)
        .toSet();
    Set<String> pendingLearningScriptCodes =
        _controller.selectedLearningScriptCodes.isEmpty
            ? Set<String>.from(allScriptCodes)
            : Set<String>.from(_controller.selectedLearningScriptCodes);
    final scriptFilterContent = _learningScriptOptions.length < 2
        ? null
        : StatefulBuilder(
            builder: (context, setInnerState) {
              Widget buildScriptChip({
                required String label,
                required bool isSelected,
                required VoidCallback onTap,
              }) {
                return GestureDetector(
                  onTap: onTap,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context)
                                .colorScheme
                                .outline
                                .withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: isSelected
                            ? Theme.of(context).colorScheme.onPrimaryContainer
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                );
              }

              Widget buildAllToggle({
                required bool allSelected,
                required VoidCallback onTap,
              }) {
                return GestureDetector(
                  onTap: onTap,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0),
                        width: 1,
                        style: BorderStyle.solid,
                      ),
                    ),
                    child: Text(
                      allSelected
                          ? AppLocalizations.of(context)!.filterAllOff
                          : AppLocalizations.of(context)!.filterAllOn,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.5),
                            fontSize: 12,
                          ),
                    ),
                  ),
                );
              }

              final allScriptsSelected =
                  pendingLearningScriptCodes.length == allScriptCodes.length &&
                      pendingLearningScriptCodes.containsAll(allScriptCodes);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RotatedBox(
                        quarterTurns: -1,
                        child: Text(
                          'SCRIPTS',
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.6),
                                    fontWeight: FontWeight.w500,
                                    letterSpacing: 0.5,
                                  ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _learningScriptOptions.map((row) {
                            final code = (row['script_code'] as String? ?? '')
                                .toLowerCase();
                            final name =
                                (row['script_name'] as String? ?? code).trim();
                            final isSelected =
                                pendingLearningScriptCodes.contains(code);
                            return buildScriptChip(
                              label: name,
                              isSelected: isSelected,
                              onTap: () {
                                setInnerState(() {
                                  if (!isSelected) {
                                    pendingLearningScriptCodes.add(code);
                                  } else if (pendingLearningScriptCodes.length >
                                      1) {
                                    pendingLearningScriptCodes.remove(code);
                                  }
                                });
                              },
                            );
                          }).toList()
                            ..add(
                              buildAllToggle(
                                allSelected: allScriptsSelected,
                                onTap: () {
                                  setInnerState(() {
                                    if (allScriptsSelected) {
                                      pendingLearningScriptCodes = <String>{};
                                    } else {
                                      pendingLearningScriptCodes =
                                          Set<String>.from(allScriptCodes);
                                    }
                                  });
                                },
                              ),
                            ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          );
    showFilterSheet(
      context: context,
      filterState: _controller,
      userId: _controller.currentUser?.id,
      onApplyFilters: ({
        Set<int>? topicIds,
        bool? showLemmasWithoutTopic,
        Set<String>? learningStatus,
      }) async {
        _controller.batchUpdateFilters(
          topicIds: topicIds,
          showLemmasWithoutTopic: showLemmasWithoutTopic,
          learningStatus: learningStatus,
          learningScriptCodes: pendingLearningScriptCodes,
        );
        // Update counters after filters are applied - reload immediately to reflect filter changes
        if (_getCurrentWidgetSettings != null) {
          final settings = _getCurrentWidgetSettings!();
          await _controller.refresh(
            cardsToLearn: settings['cardsToLearn'] as int,
            cardMode: settings['cardMode'] as String,
          );
        } else {
          await _controller.refresh();
        }
        // Also reload Leitner distribution when filters change (with updated filters)
        await _loadLeitnerDistribution();

        final user = _controller.currentUser;
        final lang = _controller.learningLanguage;
        if (user != null &&
            lang != null &&
            lang.isNotEmpty &&
            currentTopics.isNotEmpty) {
          final snapshot = LearnFilterSheetPrefs.snapshot(
            selectedTopicIds: Set<int>.from(_controller.selectedTopicIds),
            allAvailableTopicIds: currentTopics.map((t) => t.id).toSet(),
            includeWithoutTopic: _controller.showLemmasWithoutTopic,
            hasImages: _controller.hasImages,
            hasNoImages: _controller.hasNoImages,
            hasAudio: _controller.hasAudio,
            hasNoAudio: _controller.hasNoAudio,
            isComplete: _controller.isComplete,
            isIncomplete: _controller.isIncomplete,
            leitnerBins: _controller.selectedLeitnerBins,
            learningStatus: _controller.selectedLearningStatus,
            learningScriptCodes: _controller.selectedLearningScriptCodes,
          );
          await _learnFilterSheetPrefsStore.save(
            userId: user.id,
            learningLanguageCode: lang,
            prefs: snapshot,
          );
        }
      },
      topics: currentTopics,
      isLoadingTopics: _isLoadingTopics,
      topicCounts: topicCounts,
      searchQuery: _controller.searchQuery,
      onSearchQueryChanged: _handleSearchQueryChanged,
      appliedCountFiltered: _controller.filteredConceptsCount,
      appliedCountTotal: _controller.totalConceptsCount,
      fetchCountPreview: _fetchLearnCountPreview,
      trailingContent: scriptFilterContent,
    );
  }

  void _showDismissConfirmation() async {
    final hasProgress = _controller.exercisePerformances.isNotEmpty;

    if (!hasProgress) {
      // No progress to save, just dismiss
      await _controller.dismissLesson();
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
        final languagesProvider =
            Provider.of<LanguagesProvider>(context, listen: false);
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        await _loadTopics(topicsProvider);
        if (!mounted) return;
        _loadLanguages(languagesProvider);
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
    final isLoggedOut = !authProvider.isLoggedIn;
    final isSubscriber = authProvider.currentUser?.isSubscriber ?? false;

    return Scaffold(
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final l10n = AppLocalizations.of(context)!;

          // =========================
          // Main learn hub content
          // =========================
          Widget cardsTab;

          // When logged out, skip error state and show layout with empty data.
          // When logged in, show error state if there's an error.
          if (_controller.errorMessage != null && !isLoggedOut) {
            cardsTab = RefreshIndicator(
              onRefresh: _handleRefresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: MediaQuery.of(context).size.height * 0.7,
                  child: Center(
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
                            _controller.errorMessage!,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          } else if (_controller.showReportCard) {
            // Show report card if lesson finished.
            cardsTab = LessonReportCardWidget(
              performances: _controller.exercisePerformances,
              onDone: () async {
                await _handleReportCardDone();
              },
            );
          } else if (_controller.isLessonActive) {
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
            );
          } else {
            // Show start screen if lesson is not active.
            // When logged out, show dummy chart data.
            LeitnerDistribution? displayLeitnerDistribution;
            if (isLoggedOut) {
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
              displayLeitnerDistribution = _leitnerDistribution;
            }

            cardsTab = RefreshIndicator(
              onRefresh: _handleRefresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LessonStartWidget(
                      showReadyToLearnHeader: true,
                      tutorialRunId: _learnTutorialRunId,
                      cardCount: _controller.concepts.length,
                      totalConceptsCount: _controller.totalConceptsCount,
                      filteredConceptsCount: _controller.filteredConceptsCount,
                      conceptsWithBothLanguagesCount: isLoggedOut
                          ? 85
                          : _controller
                              .conceptsWithBothLanguagesCount, // dummy sum when logged out
                      conceptsWithoutCardsCount:
                          _controller.conceptsWithoutCardsCount,
                      dueCardsCount: _controller.dueCardsCount,
                      cardsToLearn: _controller.cardsToLearn,
                      cardMode: _controller.cardMode,
                      onCardsToLearnChanged: _controller.setCardsToLearn,
                      onFilterPressed: isLoggedOut
                          ? null
                          : (isSubscriber
                              ? _showFilterSheet
                              : () => showPremiumComparisonDrawer(context)),
                      onGrammarPressed:
                          isLoggedOut || widget.onOpenGrammarCatalog == null
                              ? null
                              : _openGrammarCatalogDrawer,
                      onSettingsChanged: isLoggedOut
                          ? null
                          : (cardsToLearn, cardMode) async {
                              await _controller.refresh(
                                cardsToLearn: cardsToLearn,
                                cardMode: cardMode,
                              );
                            },
                      onGenerateAndStartLesson: isLoggedOut
                          ? null
                          : (cardsToLearn, cardMode) async {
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
                      languages: _languages,
                      userId: _controller.currentUser?.id,
                      onNavigateToProfile: widget.onNavigateToProfile,
                      onRefreshLeitner:
                          isLoggedOut ? null : () => _loadLeitnerDistribution(),
                      isLoadingLeitner: isLoggedOut ? false : _isLoadingLeitner,
                      intervalStartHours:
                          _controller.currentUser?.leitnerIntervalStart ?? 23,
                      onConfigUpdated:
                          isLoggedOut ? null : _handleConfigUpdated,
                      learningLanguageCode: _controller.learningLanguage,
                      onLearningLanguageChanged: isLoggedOut
                          ? null
                          : (String? code) async {
                              final auth = Provider.of<AuthProvider>(context,
                                  listen: false);
                              final result =
                                  await auth.updateUserLanguages(null, code);
                              if (!context.mounted) return;
                              final l10n = AppLocalizations.of(context)!;
                              if (result['success'] == true) {
                                // Clear script selection when language changes to avoid stale codes from previous language.
                                _controller.batchUpdateFilters(
                                  learningScriptCodes: <String>{},
                                );
                                AppSnackbar.showSuccess(
                                    context, l10n.settingsSavedSuccessfully);
                              } else {
                                AppSnackbar.showError(
                                  context,
                                  result['message'] as String? ??
                                      l10n.profileFailedToUpdateLanguages,
                                );
                              }
                            },
                    ),
                  ],
                ),
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ScreenHeader(
                title: l10n.navLearn,
                description: l10n.learnScreenDescription,
                icon: Icons.school_rounded,
              ),
              Expanded(child: cardsTab),
            ],
          );
        },
      ),
    );
  }
}
