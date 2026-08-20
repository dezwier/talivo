part of 'dictionary_screen.dart';

class DictionaryScreenState extends State<DictionaryScreen> {
  late final DictionaryController _controller;
  late final UserCardsDataRefreshNotifier _userCardsDataRefreshNotifier;
  late final LanguageVisibilityManager _languageVisibilityManager;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _tutorialFirstCardKey = GlobalKey();
  final GlobalKey _tutorialConceptInfoKey = GlobalKey();
  final GlobalKey _tutorialLemmasKey = GlobalKey();
  final GlobalKey _tutorialExportKey = GlobalKey();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<VisibilityOptionsContentState> _visibilityContentKey =
      GlobalKey<VisibilityOptionsContentState>();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;
  Timer? _scrollDebounceTimer;
  Timer? _topicsDebounceTimer;

  // Filter state
  List<Language> _allLanguages = [];
  List<Topic> _allTopics = [];
  bool _isLoadingTopics = false;
  bool _isLoadingExport = false; // Loading state for export

  // Track previous user ID to detect login
  int? _previousUserId;
  // Track previous user languages to detect when native/learning are changed in settings
  String? _previousLangNative;
  String? _previousLangLearning;

  // Track if we need to reset visibility on login (in case languages load after login)
  bool _needsResetOnLogin = false;

  bool _hasPerformedInitialLoad = false;
  bool _hasPerformedConceptLoad = false;

  /// True only after the initial load started in _performInitialLoad has completed (success or error).
  /// Until then we show empty/loading so we never display items from any other load.
  bool _initialLoadCompleted = false;
  bool _isLanguageSwitchInProgress = false;
  bool _suppressGenerateFabDuringSwitch = false;
  final UserLanguageSwitchCoordinator _languageSwitchCoordinator =
      UserLanguageSwitchCoordinator();
  List<PairedDictionaryItem>? _frozenLanguageSwitchItems;
  List<String>? _frozenLanguagesToShow;
  Map<String, bool>? _frozenLanguageVisibility;
  String? _frozenSourceLanguageCode;
  String? _frozenTargetLanguageCode;
  List<String>? _frozenEffectiveLearningScriptCodes;

  /// Cards hub only: testing stack (reproduction front / immersion back) vs learning.
  bool _cardsTestingLayout = false;
  OverlayEntry? _cardsModeFeedbackEntry;
  final CardsFlashcardPrefsStore _cardsFlashcardPrefsStore =
      CardsFlashcardPrefsStore();
  final GlobalKey _filterButtonKey = GlobalKey();
  final GlobalKey _topicDecksTitleKey = GlobalKey();
  final GlobalKey _cardsSectionKey = GlobalKey();
  bool _showCardsHubFabs = false;
  final ValueNotifier<double> _fabOpacity = ValueNotifier(1.0);
  final Set<int> _revealedHubCardIds = <int>{};
  final CardsFilterSheetPrefsStore _cardsFilterPrefsStore =
      CardsFilterSheetPrefsStore();

  /// `"$userId|$targetLanguageCode"` after cards filter prefs were applied for this session.
  String? _cardsFilterPrefsAppliedKey;

  /// Session-only UI hides after swipe dismiss (cleared on refresh/filter/search/language change).
  final Set<int> _uiDismissedConceptIds = <int>{};

  /// Drives list rebuilds on swipe dismiss independent of [DictionaryController].
  final _HubListSpacingNotifier _hubListSpacing = _HubListSpacingNotifier();

  String _lastTrackedSearchQuery = '';

  // Helper instances
  late final DictionaryScreenDataHelper _dataHelper;
  late final DictionaryScreenExportHelper _exportHelper;
  late final DictionaryScreenHandlersHelper _handlersHelper;

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    _controller = DictionaryController(authProvider);
    _userCardsDataRefreshNotifier =
        Provider.of<UserCardsDataRefreshNotifier>(context, listen: false);
    _languageVisibilityManager = LanguageVisibilityManager();

    // Initialize helper classes
    _dataHelper = DictionaryScreenDataHelper(
      controller: _controller,
      languageVisibilityManager: _languageVisibilityManager,
      topicsProvider: topicsProvider,
      languagesProvider: languagesProvider,
      setAllLanguages: (languages) => setState(() => _allLanguages = languages),
      setAllTopics: (topics) => setState(() => _allTopics = topics),
      setIsLoadingTopics: (value) => setState(() => _isLoadingTopics = value),
      onControllerChanged: () => _onControllerChanged(),
      setState: () => setState(() {}),
      onFiltersAutoAdjusted: _persistCardsFilterPrefs,
    );

    _exportHelper = DictionaryScreenExportHelper(
      controller: _controller,
      languageVisibilityManager: _languageVisibilityManager,
      getAllLanguages: () => _allLanguages,
      getIsLoadingExport: () => _isLoadingExport,
      setIsLoadingExport: (value) => setState(() => _isLoadingExport = value),
      context: context,
      mounted: () => mounted,
      setState: () => setState(() {}),
      getIsSubscriber: () => authProvider.currentUser?.isSubscriber == true,
      onOpenPremiumDrawer: () {
        if (mounted) showPremiumComparisonDrawer(context);
      },
    );

    // Defer so we don't call setState on parent during build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onRegisterExportDrawer
          ?.call(() => _exportHelper.showExportDrawer());
    });

    _handlersHelper = DictionaryScreenHandlersHelper(
      controller: _controller,
      getAllLanguages: () => _allLanguages,
      getAllTopics: () => _allTopics,
      getIsLoadingTopics: () => _isLoadingTopics,
      context: context,
      mounted: () => mounted,
      setState: () => setState(() {}),
      persistFilterPrefs: _persistCardsFilterPrefs,
    );

    // Initialize previous user ID and languages (for detecting login and language changes)
    _previousUserId = authProvider.currentUser?.id;
    _previousLangNative = authProvider.currentUser?.langNative;
    _previousLangLearning = authProvider.currentUser?.langLearning;

    // Initial data load is deferred until the tab is first shown (see build() when isCurrentTab && !_hasPerformedInitialLoad).

    _scrollController.addListener(_onScroll);

    // Listen to provider changes
    authProvider.addListener(_onAuthChanged);
    topicsProvider.addListener(_onTopicsChanged);
    languagesProvider.addListener(_onLanguagesChanged);
    _userCardsDataRefreshNotifier.addListener(_onUserCardsDataRefresh);

    // Listen to controller changes to update language visibility when user loads
    _controller.addListener(_onControllerChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_reloadCardsFlashcardTestingPref());
      _ensureFiltersForProcessingStoreCards();
    });

    final refreshBridge =
        Provider.of<PendingCardsRefreshBridge>(context, listen: false);
    refreshBridge.onRegisterPendingChrome = (chrome) {
      if (!mounted) return;
      _enableFiltersForConceptChrome(chrome);
      Provider.of<CardProcessingStore>(context, listen: false)
          .markRecentlyTouched(chrome.conceptId);
      _controller.insertConceptChromeAtTop(chrome);
    };
    Future<void> refreshConceptFromServer(
      int conceptId, {
      required bool finalizePending,
    }) async {
      if (!mounted) return;
      final store = Provider.of<CardProcessingStore>(context, listen: false);
      store.beginRefreshingConcept(conceptId);
      try {
        final stableChrome = store.chromeFor(conceptId);
        final refreshed = await _controller.refreshConceptItem(
          conceptId,
          stableChrome: stableChrome,
        );
        if (mounted && refreshed) {
          for (final item in _controller.filteredItems) {
            if (item.conceptId == conceptId) {
              store.setLemmaPayload(conceptId, item);
              break;
            }
          }
          if (finalizePending) {
            store.completeGeneration(conceptId);
          }
        }
      } finally {
        if (mounted) {
          store.endRefreshingConcept(conceptId);
        }
      }
    }

    refreshBridge.onConceptPartialUpdate = (conceptId) =>
        refreshConceptFromServer(conceptId, finalizePending: false);
    refreshBridge.onConceptReady = (conceptId) =>
        refreshConceptFromServer(conceptId, finalizePending: true);
  }

  void _enableFiltersForConceptChrome(DictionaryConceptChrome chrome) {
    final topicIds = topicIdsFromConceptTopicMaps(chrome.topics);
    if (_controller.enableFiltersForConceptTopics(
      topicIds: topicIds,
      hasNoTopic: topicIds.isEmpty,
    )) {
      unawaited(_persistCardsFilterPrefs());
    }
  }

  /// Cards created before the dictionary tab mounted still need matching filters.
  void _ensureFiltersForProcessingStoreCards() {
    if (!mounted) return;
    final store = Provider.of<CardProcessingStore>(context, listen: false);
    final allTopicIds = <int>{};
    var needsNoTopic = false;
    final seen = <int>{};
    for (final id in [
      ...store.pendingConceptIds,
      ...store.recentlyTouchedConceptIdsNewestFirst,
    ]) {
      if (!seen.add(id)) continue;
      final chrome = store.chromeFor(id);
      if (chrome == null) continue;
      final ids = topicIdsFromConceptTopicMaps(chrome.topics);
      if (ids.isEmpty) {
        needsNoTopic = true;
      } else {
        allTopicIds.addAll(ids);
      }
    }
    if (!needsNoTopic && allTopicIds.isEmpty) return;
    if (_controller.enableFiltersForConceptTopics(
      topicIds: allTopicIds,
      hasNoTopic: needsNoTopic,
    )) {
      unawaited(_persistCardsFilterPrefs());
    }
  }

  List<PairedDictionaryItem> _mergedDisplayItems(
    CardProcessingStore processingStore,
  ) {
    final base = _isLanguageSwitchInProgress
        ? (_frozenLanguageSwitchItems ?? _controller.filteredItems)
        : _controller.filteredItems;
    return buildDictionaryDisplayItems(
      serverItems: base,
      processingStore: processingStore,
    );
  }

  /// Fetches full lemma rows for pinned recent cards missing from the list page.
  Future<void> _hydrateRecentlyTouchedLemmas() async {
    if (!mounted) return;
    final store = Provider.of<CardProcessingStore>(context, listen: false);
    final ids = store.recentlyTouchedConceptIdsNewestFirst;
    if (ids.isEmpty) return;

    final serverById = {
      for (final item in _controller.filteredItems) item.conceptId: item,
    };
    var changed = false;

    for (final conceptId in ids) {
      if (!mounted) break;
      if (!serverById.containsKey(conceptId)) continue;
      final server = serverById[conceptId];
      if (server != null && server.cards.isNotEmpty) {
        store.setLemmaPayload(conceptId, server);
        continue;
      }
      final cached = store.lemmaPayloadFor(conceptId);
      if (cached != null && cached.cards.isNotEmpty) {
        continue;
      }

      final refreshed = await _controller.refreshConceptItem(
        conceptId,
        stableChrome: store.chromeFor(conceptId),
      );
      if (!mounted) break;
      if (!refreshed) continue;
      changed = true;
      for (final item in _controller.filteredItems) {
        if (item.conceptId == conceptId) {
          store.setLemmaPayload(conceptId, item);
          break;
        }
      }
    }

    if (changed && mounted) {
      setState(() {});
    }
  }

  /// Runs languages/topics/prefs so the hub strip can render. Concept fetch is
  /// separate when [DictionaryScreen.deferConceptLoadUntilVisible] is set.
  void _performInitialLoad() {
    if (!mounted) return;
    final processingStore =
        Provider.of<CardProcessingStore>(context, listen: false);
    _controller.prepareForFirstDisplay(
      preserveRows: processingStore.rowsToPreserveOnDictionaryReload(),
    );
    _controller.beginInitialization();
    _dataHelper.loadLanguages();
    _dataHelper.loadTopics();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        if (widget.topicId != null) {
          _controller.batchUpdateFilters(
            topicIds: {widget.topicId!},
            showLemmasWithoutTopic: false,
          );
        }
        if (widget.topicId == null) {
          await _ensureCardsFilterSheetPrefsApplied();
        }
        _syncLanguageVisibilityToUser(forceReset: true);
        _controller.endInitialization();
        if (!mounted) return;
        if (_controller.currentUser == null) {
          setState(() => _initialLoadCompleted = true);
          return;
        }
        if (widget.showTopicDeckStrip) {
          _constrainHubTopicFilter();
        }
        _ensureConceptLoadStarted();
      });
    });
  }

  void _ensureConceptLoadStarted() {
    if (!mounted || _hasPerformedConceptLoad) return;
    if (_controller.currentUser == null) {
      _hasPerformedConceptLoad = true;
      _initialLoadCompleted = true;
      setState(() {});
      return;
    }
    _hasPerformedConceptLoad = true;
    _controller.enableListFetches();
    _controller.initialize(onFirstLoadComplete: () {
      if (!mounted) return;
      setState(() => _initialLoadCompleted = true);
      unawaited(_hydrateRecentlyTouchedLemmas());
    });
    setState(() {});
  }

  List<Topic> _personalHubTopics() {
    return FilterSheetTopicOrder.flattened(
      TopicDeckHubSelection.personalHubTopics(
        _allTopics,
        _controller.currentUser?.id,
      ),
      userId: _controller.currentUser?.id,
    );
  }

  /// Hub "All" is own / shared / followed decks, not the public catalog.
  void _constrainHubTopicFilter() {
    if (_allTopics.isEmpty) return;
    final hubIds = _personalHubTopics().map((t) => t.id).toSet();
    final selected = _controller.selectedTopicIds;
    final allProvider = _controller.allAvailableTopicIds ??
        _allTopics.map((t) => t.id).toSet();
    final looksLikeAll = selected.isEmpty ||
        ConceptFilterSheetPrefs.isFullTopicSelection(selected, allProvider) ||
        TopicDeckHubSelection.isAllSelected(
          selectedTopicIds: selected,
          hubTopicIds: hubIds,
          showLemmasWithoutTopic: _controller.showLemmasWithoutTopic,
        );
    if (looksLikeAll) {
      _controller.batchUpdateFilters(
        topicIds: hubIds,
        showLemmasWithoutTopic: true,
      );
      return;
    }
    final next = selected.intersection(hubIds);
    if (next.isEmpty) {
      _controller.batchUpdateFilters(
        topicIds: hubIds,
        showLemmasWithoutTopic: true,
      );
    } else if (next.length != selected.length) {
      _controller.batchUpdateFilters(topicIds: next);
    }
  }

  void _updateDictionaryScreenState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  void _clearUiDismissedConceptIds() {
    if (_uiDismissedConceptIds.isEmpty) return;
    _uiDismissedConceptIds.clear();
    _notifyHubListSpacingChanged();
  }

  void _notifyHubListSpacingChanged() {
    if (!mounted) return;
    setState(() {});
    _hubListSpacing.ping();
  }

  List<PairedDictionaryItem>? _displayItemsForBody() {
    if (!_isLanguageSwitchInProgress) return null;
    return _frozenLanguageSwitchItems;
  }

  List<PairedDictionaryItem> _hubDisplayItems() {
    final frozen = _displayItemsForBody();
    final List<PairedDictionaryItem> base;
    if (frozen != null) {
      base = frozen;
    } else if (_controller.currentUser != null) {
      final store = Provider.of<CardProcessingStore>(context, listen: false);
      base = _mergedDisplayItems(store);
    } else {
      base = [dictionaryLoggedOutDummyItem];
    }
    if (_uiDismissedConceptIds.isEmpty) return base;
    return base
        .where((i) => !_uiDismissedConceptIds.contains(i.conceptId))
        .toList();
  }

  bool _isFirstHubListItem(PairedDictionaryItem item) {
    final items = _hubDisplayItems();
    return items.isNotEmpty && items.first.conceptId == item.conceptId;
  }

  Future<void> _onDictionaryRefresh() async {
    final extra = widget.onHubRefreshExtra;
    if (!_hasPerformedConceptLoad) {
      if (extra != null) await extra();
      return;
    }
    _clearUiDismissedConceptIds();
    Provider.of<CardProcessingStore>(context, listen: false)
        .promoteAwaitingRefreshPins();
    await Future.wait([
      _controller.refresh().then((_) => _hydrateRecentlyTouchedLemmas()),
      if (extra != null) extra(),
    ]);
  }

  void _syncFilteredCardCountNotifier() {
    final n = widget.filteredCardCountNotifier;
    if (n == null || !mounted) return;
    final isLoggedIn = _controller.currentUser != null;
    if (!isLoggedIn || !_initialLoadCompleted) {
      if (n.value != null) n.value = null;
      return;
    }
    final count = _controller.totalItems;
    if (n.value != count) n.value = count;
  }

  void _onAuthChanged() {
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

    // Detect login (was null, now not null)
    final wasLoggedOut = transition.wasLoggedOut;
    final isNowLoggedIn = transition.isNowLoggedIn;
    final userSwitched = transition.userSwitched;

    if (!isNowLoggedIn || userSwitched) {
      _needsResetOnLogin = false;
      _cardsFilterPrefsAppliedKey = null;
    }

    // If user just logged in, reset language visibility settings
    if (wasLoggedOut && isNowLoggedIn) {
      if (_allLanguages.isNotEmpty) {
        final sourceCode = currentUser?.langNative;
        final targetCode = currentUser?.langLearning;
        _languageVisibilityManager.initializeForLoggedInUser(
          _allLanguages,
          sourceCode,
          targetCode,
          forceReset: true,
        );
        final visibleCodes =
            _languageVisibilityManager.getVisibleLanguageCodes();
        _controller.beginInitialization();
        _controller.setVisibleLanguageCodes(visibleCodes);
        _controller.setLanguageCodes(visibleCodes);
        _controller.endInitialization();
        _needsResetOnLogin = false;
      } else {
        _needsResetOnLogin = true;
      }
    }

    // If same user changed native/learning language in settings, update dictionary visibility and refresh
    final languagesChanged = transition.languagesChangedForSameUser;
    bool didHandleLanguageSwitch = false;
    if (isNowLoggedIn && languagesChanged) {
      _cardsFilterPrefsAppliedKey = null;
      // Prefer profile codes even when the catalog is still empty so we never
      // leave Cards on a previous learning language (and its disk cache).
      final visibleCodes = _buildVisibleCodesForUser(currentUser);
      if (visibleCodes.isNotEmpty) {
        didHandleLanguageSwitch = true;
        final switchToken = _languageSwitchCoordinator.beginSwitch();
        _beginLanguageSwitchUiFreeze(
          frozenSourceCode: _previousLangNative,
          frozenTargetCode: _previousLangLearning,
        );
        unawaited(_runAtomicLanguageSwitch(
          switchToken: switchToken,
          sourceCode: currentUser?.langNative,
          targetCode: currentUser?.langLearning,
          visibleCodes: visibleCodes,
        ));
      }
    }

    _previousUserId = currentUserId;
    _previousLangNative = currentUser?.langNative;
    _previousLangLearning = currentUser?.langLearning;
    if (!didHandleLanguageSwitch) {
      _controller.beginInitialization();
      _dataHelper.loadTopics();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.endInitialization();
      });
    }
    if (mounted && !didHandleLanguageSwitch) {
      setState(() {});
    }
    if (!didHandleLanguageSwitch) {
      unawaited(_reloadCardsFlashcardTestingPref());
    }
  }

  void _onTopicsChanged() {
    if (_isLanguageSwitchInProgress) return;
    // Sync topic filter from provider only; do not full-refresh dictionary (reduces API storm on app start).
    // User can pull-to-refresh to refetch dictionary when needed.
    _topicsDebounceTimer?.cancel();
    _topicsDebounceTimer = Timer(const Duration(milliseconds: 400), () {
      _topicsDebounceTimer = null;
      if (!mounted) return;
      _controller.beginInitialization();
      _dataHelper.loadTopics();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.endInitialization();
        if (widget.showTopicDeckStrip) {
          _constrainHubTopicFilter();
        }
      });
      // Keep topics/filter metadata in sync without forcing background refreshes.
      if (mounted) setState(() {});
    });
  }

  void _onLanguagesChanged() {
    if (_isLanguageSwitchInProgress) return;
    // Update languages when provider changes
    _controller.beginInitialization();
    _dataHelper.loadLanguages();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final synced = _syncLanguageVisibilityToUser();
      _controller.endInitialization();
      if (synced && _initialLoadCompleted) {
        unawaited(_controller.refresh());
      }
    });
  }

  @override
  void dispose() {
    _cardsModeFeedbackEntry?.remove();
    _cardsModeFeedbackEntry = null;
    _removeTutorialOverlay();
    _scrollDebounceTimer?.cancel();
    _topicsDebounceTimer?.cancel();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    authProvider.removeListener(_onAuthChanged);
    topicsProvider.removeListener(_onTopicsChanged);
    languagesProvider.removeListener(_onLanguagesChanged);
    _userCardsDataRefreshNotifier.removeListener(_onUserCardsDataRefresh);
    _controller.removeListener(_onControllerChanged);
    Provider.of<PendingCardsRefreshBridge>(context, listen: false)
        .onConceptReady = null;
    _scrollController.dispose();
    _fabOpacity.dispose();
    _controller.dispose();
    _hubListSpacing.dispose();
    super.dispose();
  }

  Future<void> _refreshConceptInPlace(int conceptId) async {
    Provider.of<CardProcessingStore>(context, listen: false)
        .recordInPlaceActivity(conceptId);
    await _controller.refreshConceptItem(conceptId);
  }

  Future<void> _handleItemUpdated(PairedDictionaryItem item) async {
    final topicIds = topicIdsFromConceptTopicMaps(item.topics);
    if (_controller.enableFiltersForConceptTopics(
      topicIds: topicIds,
      hasNoTopic: topicIds.isEmpty,
    )) {
      unawaited(_persistCardsFilterPrefs());
    }
    // Refresh only the edited concept item to avoid rebuilding the full list.
    final store = Provider.of<CardProcessingStore>(context, listen: false);
    final refreshed = await _controller.refreshConceptItem(
      item.conceptId,
      stableChrome: store.chromeFor(item.conceptId),
    );
    if (!mounted || !refreshed) return;
    for (final row in _controller.filteredItems) {
      if (row.conceptId == item.conceptId) {
        store.setLemmaPayload(item.conceptId, row);
        store.recordInPlaceActivity(item.conceptId);
        break;
      }
    }
  }

  void _onControllerChanged() {
    if (_isLanguageSwitchInProgress) return;
    final searchQuery = _controller.searchQuery;
    if (searchQuery != _lastTrackedSearchQuery) {
      _lastTrackedSearchQuery = searchQuery;
      _clearUiDismissedConceptIds();
    }
    if (!_initialLoadCompleted) {
      _dataHelper.handleControllerChanged(_allLanguages, _needsResetOnLogin);
      if (_needsResetOnLogin) {
        _needsResetOnLogin = false;
      }
    }
    unawaited(
      FilterSheetResourceCache.instance.prefetchLanguageScripts(
        _controller.targetLanguageCode,
      ),
    );
    final nativeCode = Provider.of<AuthProvider>(context, listen: false)
        .currentUser
        ?.langNative;
    unawaited(
        FilterSheetResourceCache.instance.prefetchLanguageScripts(nativeCode));
    _syncFilteredCardCountNotifier();
  }

  void _onUserCardsDataRefresh() {
    if (!mounted) return;
    if (_controller.currentUser == null) return;
    if (!_initialLoadCompleted) return;
    // Keep the current dictionary list stable; avoid background reload storms.
  }

  void showExportDrawer(BuildContext context) {
    _exportHelper.showExportDrawer();
  }

  void showFilteringMenu(BuildContext context) {
    _syncLanguageVisibilityToUser();
    final learning = _controller.targetLanguageCode;
    final peekRows = (learning != null && learning.isNotEmpty)
        ? (FilterSheetResourceCache.instance.peekLanguageScripts(learning) ??
            <Map<String, dynamic>>[])
        : <Map<String, dynamic>>[];
    final allScriptCodesFromPeek = peekRows
        .map((row) => (row['script_code'] as String?)?.toLowerCase() ?? '')
        .where((code) => code.isNotEmpty)
        .toSet();

    final scriptCodes = FilterSheetPendingScriptCodes(
      _controller.selectedLearningScriptCodes.isEmpty
          ? Set<String>.from(allScriptCodesFromPeek)
          : Set<String>.from(_controller.selectedLearningScriptCodes),
    );

    final trailing = DictionaryFilterSheetTrailingHost(
      learningLanguageCode: learning,
      scriptCodes: scriptCodes,
      controller: _controller,
      visibilityContentKey: _visibilityContentKey,
    );

    _handlersHelper.showFilteringMenu(
      trailingContent: trailing,
      onTrailingApplyPending: () =>
          _visibilityContentKey.currentState?.applyPendingChanges(),
      pendingScriptCodes:
          (learning != null && learning.isNotEmpty) ? scriptCodes : null,
      hideTopicsSection: widget.compactHubLayout,
      onApplied: () async {
        _clearUiDismissedConceptIds();
        // Re-assert native/learning in case a language switch raced the filter.
        _syncLanguageVisibilityToUser();
        await _persistCardsFilterPrefs();
      },
    );
  }

  /// Starts the dictionary cards / FAB tutorial (used by Cards hub info button).
  void startDictionaryTutorial() => _startDictionaryTutorial();

  void _onScroll() {
    // Debounce scroll events to reduce CPU usage
    _scrollDebounceTimer?.cancel();
    _scrollDebounceTimer = Timer(const Duration(milliseconds: 200), () {
      _updateCardsHubFabVisibility();
      if (!_hasPerformedConceptLoad) return;
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent * 0.8) {
        _controller.loadMoreDictionary();
      }
    });
  }

  void _refreshFabOpacity() {
    final next = widget.compactHubLayout && !_showCardsHubFabs
        ? 0.0
        : (_suppressGenerateFabDuringSwitch ? 0.0 : 1.0);
    if (_fabOpacity.value != next) {
      _fabOpacity.value = next;
    }
  }

  void _updateCardsHubFabVisibility() {
    if (!widget.compactHubLayout || !widget.showTopicDeckStrip) return;
    if (!_scrollController.hasClients) return;
    final ctx = _cardsSectionKey.currentContext;
    if (ctx == null) {
      if (_showCardsHubFabs) {
        _showCardsHubFabs = false;
        _refreshFabOpacity();
      }
      return;
    }
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final cardsTop = box.localToGlobal(Offset.zero).dy;
    final scrollBox = _scrollController.position.context.notificationContext
        ?.findRenderObject() as RenderBox?;
    final viewportTop = (scrollBox != null && scrollBox.hasSize)
        ? scrollBox.localToGlobal(Offset.zero).dy
        : MediaQuery.paddingOf(context).top;
    // Show FABs only once the card list has reached the top of the hub
    // viewport (topic decks have scrolled off).
    final reached = cardsTop <= viewportTop + 12;
    if (reached != _showCardsHubFabs) {
      _showCardsHubFabs = reached;
      _refreshFabOpacity();
    }
  }

  /// Scrolls the dictionary list back to the start.
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  /// Scrolls so a little space sits above the Topic Decks title.
  void scrollToTopicDecks() {
    const extraTop = 20.0;
    final ctx = _topicDecksTitleKey.currentContext;
    if (ctx != null && _scrollController.hasClients) {
      final box = ctx.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        final titleTop = box.localToGlobal(Offset.zero).dy;
        final scrollBox = _scrollController.position.context.notificationContext
            ?.findRenderObject() as RenderBox?;
        final viewportTop = (scrollBox != null && scrollBox.hasSize)
            ? scrollBox.localToGlobal(Offset.zero).dy
            : 0.0;
        final target = (_scrollController.offset + titleTop - viewportTop - extraTop)
            .clamp(0.0, _scrollController.position.maxScrollExtent);
        unawaited(
          _scrollController.animateTo(
            target,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          ),
        );
        return;
      }
    }
    scrollToTop();
  }

  @override
  Widget build(BuildContext context) => buildDictionaryScreen(context);
}

class _HubListSpacingNotifier extends ChangeNotifier {
  void ping() => notifyListeners();
}
