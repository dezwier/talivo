part of 'dictionary_screen.dart';

class DictionaryScreenState extends State<DictionaryScreen> {
  late final DictionaryController _controller;
  late final LanguageVisibilityHelper _languageVisibilityManager;

  /// Captured in [initState]; `dispose` cannot look providers up by context.
  late final AuthProvider _authProviderRef;
  late final TopicsProvider _topicsProviderRef;
  late final LanguagesProvider _languagesProviderRef;
  late final PendingCardsRefreshBridge _refreshBridgeRef;
  late final PendingCardsListCallbacks _pendingCardsCallbacks;

  /// Torn off once: every tear-off of an extension method is a new closure.
  late final VoidCallback _changeSentListener = _onLanguageChangeSent;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _createFabKey = GlobalKey();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<VisibilityOptionsContentState> _visibilityContentKey =
      GlobalKey<VisibilityOptionsContentState>();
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

  /// The word whose full card was opened from the grid: the full cards show over it.
  int? _openConceptId;

  /// Where the grid's small cards are: the full cards open out of them and close into them.
  final CardGridAnchors<int> _tileAnchors = CardGridAnchors<int>();
  final GlobalKey _filterButtonKey = GlobalKey();

  /// The connection at the last build, and whether it came back since the list last loaded
  /// ([_followConnection]).
  bool? _wasOnline;
  bool _reloadsWhenInView = false;

  /// The API took a change of languages that waited, and the list has not loaded since.
  bool _languageChangeSent = false;
  final ValueNotifier<double> _fabOpacity = ValueNotifier(1.0);
  late final ConceptFilterSheetPrefsStore _cardsFilterPrefsStore =
      ConceptFilterSheetPrefsStore.forScope(ConceptFilterSheetPrefsScope.cards, kind: widget.kind);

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
  late final DictionaryScreenActionHelper _handlersHelper;

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    _authProviderRef = authProvider;
    _topicsProviderRef = topicsProvider;
    _languagesProviderRef = languagesProvider;
    final connectivity = Provider.of<ConnectivityProvider>(context, listen: false);
    _controller = DictionaryController(authProvider, kind: widget.kind, isOnline: () => connectivity.isOnline);
    _languageVisibilityManager = LanguageVisibilityHelper();

    _dataHelper = DictionaryScreenDataHelper(
      controller: _controller,
      languageVisibilityManager: _languageVisibilityManager,
      topicsProvider: topicsProvider,
      languagesProvider: languagesProvider,
      setAllLanguages: (languages) => _updateDictionaryScreenState(() => _allLanguages = languages),
      setAllTopics: (topics) => _updateDictionaryScreenState(() => _allTopics = topics),
      setIsLoadingTopics: (value) => _updateDictionaryScreenState(() => _isLoadingTopics = value),
      onControllerChanged: () => _onControllerChanged(),
      setState: () => _updateDictionaryScreenState(() {}),
      onFiltersAutoAdjusted: _persistCardsFilterPrefsOnceApplied,
      singleTopic: widget.topicId != null,
    );

    _exportHelper = DictionaryScreenExportHelper(
      controller: _controller,
      languageVisibilityManager: _languageVisibilityManager,
      getAllLanguages: () => _allLanguages,
      getIsLoadingExport: () => _isLoadingExport,
      setIsLoadingExport: (value) => setState(() => _isLoadingExport = value),
      context: context,
      mounted: () => mounted,
      setState: () => _updateDictionaryScreenState(() {}),
      getIsSubscriber: () => authProvider.currentUser?.isSubscriber == true,
      onOpenPremiumDrawer: () {
        if (mounted) showPremiumComparisonDrawer(context, source: 'export');
      },
    );

    // Defer so we don't call setState on parent during build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onRegisterExportDrawer
          ?.call(() => _exportHelper.showExportDrawer());
    });

    _handlersHelper = DictionaryScreenActionHelper(
      controller: _controller,
      getAllLanguages: () => _allLanguages,
      getAllTopics: () => _allTopics,
      getIsLoadingTopics: () => _isLoadingTopics,
      context: context,
      isOffline: () => _isOffline,
      mounted: () => mounted,
      setState: () => _updateDictionaryScreenState(() {}),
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
    authProvider.languageChangesSent.addListener(_changeSentListener);
    topicsProvider.addListener(_onTopicsChanged);
    languagesProvider.addListener(_onLanguagesChanged);

    // Listen to controller changes to update language visibility when user loads
    _controller.addListener(_onControllerChanged);

    // Immersion or test: every card's faces follow.
    CardsView.instance.addListener(_onCardsViewChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureFiltersForProcessingStoreCards();
    });

    _refreshBridgeRef =
        Provider.of<PendingCardsRefreshBridge>(context, listen: false);
    void registerPendingChrome(DictionaryConceptChrome chrome) {
      if (!mounted) return;
      _enableFiltersForConceptChrome(chrome);
      Provider.of<CardProcessingStore>(context, listen: false)
          .markRecentlyTouched(chrome.conceptId);
      _controller.insertConceptChromeAtTop(chrome);
    }

    Future<void> refreshConceptFromServer(
      int conceptId, {
      required bool finalizePending,
    }) async {
      if (!mounted) return;
      final store = Provider.of<CardProcessingStore>(context, listen: false);
      store.beginRefreshingConcept(conceptId);
      try {
        final refreshed = await _controller.refreshConceptItem(
          conceptId,
          stableChrome: store.chromeFor(conceptId),
        );
        if (mounted && refreshed) {
          for (final item in _controller.filteredItems) {
            if (item.conceptId == conceptId) {
              store.setLemmaPayload(conceptId, item);
              break;
            }
          }
        }
      } finally {
        // The store is app-wide: a failed generation or refresh must not
        // leave a spinner card that cannot be deleted.
        if (finalizePending) store.completeGeneration(conceptId);
        store.endRefreshingConcept(conceptId);
      }
    }

    _pendingCardsCallbacks = PendingCardsListCallbacks(
      onConceptReady: (conceptId) =>
          refreshConceptFromServer(conceptId, finalizePending: true),
      onConceptPartialUpdate: (conceptId) =>
          refreshConceptFromServer(conceptId, finalizePending: false),
      onRegisterPendingChrome: registerPendingChrome,
      onCardsMoved: () async {
        if (mounted && _hasPerformedConceptLoad) await _controller.refresh();
      },
    );
    _refreshBridgeRef.attach(widget.kind, _pendingCardsCallbacks);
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
      ...store.pendingConceptIdsOf(widget.kind),
      ...store.recentlyTouchedConceptIdsNewestFirst,
    ]) {
      if (!seen.add(id)) continue;
      final chrome = store.chromeFor(id);
      if (chrome == null || chrome.kind != widget.kind) continue;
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
      kind: widget.kind,
    );
  }

  /// Fetches full lemma rows for pinned recent cards missing from the list page.
  Future<void> _hydrateRecentlyTouchedLemmas() async {
    if (!mounted) return;
    final store = Provider.of<CardProcessingStore>(context, listen: false);
    final changed = await _dataHelper.hydrateRecentlyTouchedLemmas(
      store,
      isMounted: () => mounted,
    );
    if (changed && mounted) setState(() {});
  }

  /// Runs languages/topics/prefs so the hub strip can render. Concept fetch is
  /// separate when [DictionaryScreen.deferConceptLoadUntilVisible] is set.
  void _performInitialLoad() {
    if (!mounted) return;
    _controller.prepareForFirstDisplay();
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

  Future<void> _onDictionaryRefresh() async {
    if (_isOffline) return;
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
    // Without a connection no more cards come than those listed.
    final count = _isOffline ? _controller.pairedItems.length : _controller.totalItems;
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
  }

  void _onTopicsChanged() {
    if (_isLanguageSwitchInProgress) return;
    // Syncs the topic filter. The list loads again only when that filter
    // changed: after a sign-in the account's topics (A1.1 for a new one)
    // arrive after its first page, which was asked with no topics. A refresh
    // that changes nothing does not reload (no API storm on app start).
    _topicsDebounceTimer?.cancel();
    _topicsDebounceTimer = Timer(const Duration(milliseconds: 400), () {
      _topicsDebounceTimer = null;
      if (!mounted) return;
      final filterBefore = _dataHelper.topicFilterSignature();
      _controller.beginInitialization();
      _dataHelper.loadTopics();
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        // The account's saved filter for this language, or A1.1 for one new
        // on this device: its topics are in now.
        await _ensureCardsFilterSheetPrefsApplied();
        if (!mounted) return;
        _controller.endInitialization();
        if (_hasPerformedConceptLoad &&
            !_isLanguageSwitchInProgress &&
            _controller.currentUser != null &&
            _dataHelper.topicFilterSignature() != filterBefore) {
          _controller.reloadFirstPage();
        }
      });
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
    _topicsDebounceTimer?.cancel();
    _authProviderRef.removeListener(_onAuthChanged);
    _authProviderRef.languageChangesSent.removeListener(_changeSentListener);
    _topicsProviderRef.removeListener(_onTopicsChanged);
    _languagesProviderRef.removeListener(_onLanguagesChanged);
    _controller.removeListener(_onControllerChanged);
    CardsView.instance.removeListener(_onCardsViewChanged);
    _refreshBridgeRef.detach(widget.kind, _pendingCardsCallbacks);
    _scrollController.dispose();
    _fabOpacity.dispose();
    _controller.dispose();
    _hubListSpacing.dispose();
    super.dispose();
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
    if (!_isOffline) {
      final scripts = FilterSheetResourceCache.instance;
      unawaited(scripts.prefetchLanguageScripts(_controller.targetLanguageCode));
      unawaited(scripts.prefetchLanguageScripts(_controller.currentUser?.langNative));
    }
    _syncFilteredCardCountNotifier();
    // A list too short to scroll gets no scroll event: its next page is asked for here.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (_scrollController.position.maxScrollExtent <= 0) _onScroll();
    });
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
      online: !_isOffline,
    );

    _handlersHelper.showFilteringMenu(
      trailingContent: trailing,
      onTrailingApplyPending: () =>
          _visibilityContentKey.currentState?.applyPendingChanges(),
      pendingScriptCodes:
          (learning != null && learning.isNotEmpty) ? scriptCodes : null,
      onApplied: () async {
        _clearUiDismissedConceptIds();
        // Re-assert native/learning in case a language switch raced the filter.
        _syncLanguageVisibilityToUser();
        await _persistCardsFilterPrefs();
      },
    );
  }

  /// Asks for the next page while three screens of cards are still ahead, on every scroll
  /// event: a fling never reaches the end before the fetch has started.
  void _onScroll() {
    if (!_hasPerformedConceptLoad || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.extentAfter < 3 * position.viewportDimension) {
      _controller.loadMoreDictionary();
    }
  }

  void _refreshFabOpacity() {
    final next = _suppressGenerateFabDuringSwitch ? 0.0 : 1.0;
    if (_fabOpacity.value != next) {
      _fabOpacity.value = next;
    }
  }

  @override
  void didUpdateWidget(covariant DictionaryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Full cards left open would keep Back for themselves on the other tabs.
    if (!widget.isCurrentTab && oldWidget.isCurrentTab) _openConceptId = null;
  }

  void _onCardsViewChanged() {
    if (mounted) setState(() {});
  }

  /// Scrolls the grid back to the start, and closes the full cards.
  void scrollToTop() {
    if (_openConceptId != null) setState(() => _openConceptId = null);
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) => buildDictionaryScreen(context);
}

class _HubListSpacingNotifier extends ChangeNotifier {
  void ping() => notifyListeners();
}
