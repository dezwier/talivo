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

  /// True only after the initial load started in _performInitialLoad has completed (success or error).
  /// Until then we show empty/loading so we never display items from any other load.
  bool _initialLoadCompleted = false;
  bool _isDictionaryScrolling = false;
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
  final CardsFilterSheetPrefsStore _cardsFilterPrefsStore =
      CardsFilterSheetPrefsStore();

  /// `"$userId|$targetLanguageCode"` after cards filter prefs were applied for this session.
  String? _cardsFilterPrefsAppliedKey;

  /// Session-only UI hides after swipe dismiss (cleared on refresh/filter/search/language change).
  final Set<int> _uiDismissedConceptIds = <int>{};

  /// While the top hub card collapses, the next card gets [kDictionaryFirstCardExtraTopSpacing].
  int? _hubPromotingTopInsetAfterConceptId;

  /// Drives list row padding updates (swipe dismiss) independent of [DictionaryController].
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
    });

    final refreshBridge =
        Provider.of<PendingCardsRefreshBridge>(context, listen: false);
    refreshBridge.onRegisterPendingChrome = (chrome) {
      if (!mounted) return;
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

  Future<void> _onDictionaryPullRefresh() async {
    await _controller.refresh();
    await _hydrateRecentlyTouchedLemmas();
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

  /// Runs the first-time data load (dictionary, languages, topics, card generation state). Called when the tab becomes current.
  void _performInitialLoad() {
    if (!mounted) return;
    final processingStore =
        Provider.of<CardProcessingStore>(context, listen: false);
    // Clear any items loaded in background (e.g. from topics-changed before tab was shown) so we never show wrong cards first.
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
        // Apply persisted filter prefs before the first dictionary request so
        // startup performs a single load with the correct filters.
        if (widget.topicId == null) {
          await _ensureCardsFilterSheetPrefsApplied();
        }
        _controller.initialize(onFirstLoadComplete: () {
          if (!mounted) return;
          setState(() => _initialLoadCompleted = true);
          unawaited(_hydrateRecentlyTouchedLemmas());
        });
        _controller.endInitialization();
        if (mounted) setState(() {});
      });
    });
  }

  void _updateDictionaryScreenState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  void _clearUiDismissedConceptIds() {
    if (_uiDismissedConceptIds.isEmpty &&
        _hubPromotingTopInsetAfterConceptId == null) {
      return;
    }
    _uiDismissedConceptIds.clear();
    _hubPromotingTopInsetAfterConceptId = null;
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

  /// Concept ids that receive [kDictionaryFirstCardExtraTopSpacing] (visible top + successor while top dismisses).
  Set<int> _hubTopInsetConceptIds() {
    final items = _hubDisplayItems();
    if (items.isEmpty) return const {};
    final ids = <int>{items.first.conceptId};
    if (_hubPromotingTopInsetAfterConceptId != null &&
        items.length >= 2 &&
        items.first.conceptId == _hubPromotingTopInsetAfterConceptId) {
      ids.add(items[1].conceptId);
    }
    return ids;
  }

  Future<void> _onDictionaryRefresh() async {
    _clearUiDismissedConceptIds();
    await _controller.refresh();
    await _hydrateRecentlyTouchedLemmas();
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
      _controller.endInitialization();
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
    _controller.dispose();
    _hubListSpacing.dispose();
    super.dispose();
  }

  Future<void> _handleItemUpdated(PairedDictionaryItem item) async {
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
        store.markRecentlyTouched(item.conceptId);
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
      onApplied: () async {
        _clearUiDismissedConceptIds();
        await _persistCardsFilterPrefs();
      },
    );
  }

  /// Starts the dictionary cards / FAB tutorial (used by Cards hub info button).
  void startDictionaryTutorial() => _startDictionaryTutorial();

  void _onScroll() {
    // Cancel previous timer
    _scrollDebounceTimer?.cancel();

    // Debounce scroll events to reduce CPU usage
    _scrollDebounceTimer = Timer(const Duration(milliseconds: 200), () {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent * 0.8) {
        // Load more when 80% scrolled
        _controller.loadMoreDictionary();
      }
    });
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    if (widget.isCurrentTab) {
      StartupTrace.mark('dictionary_tab_visible');
    }
    if ((widget.isCurrentTab || widget.forceInitialLoad) &&
        !_hasPerformedInitialLoad) {
      _hasPerformedInitialLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _performInitialLoad();
      });
      // First time showing tab: show loading immediately so we never paint stale items from background loads.
      if (_controller.currentUser != null) {
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      }
    }
    final processingStore = context.watch<CardProcessingStore>();
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, _hubListSpacing]),
      builder: (context, _) {
        final isLoggedIn = _controller.currentUser != null;
        final mergedItems = isLoggedIn
            ? _mergedDisplayItems(processingStore)
            : null;
        // When logged out, show body immediately with dummy card (no loading).
        // When logged in, show empty/loading until OUR initial load has completed; never show items from any other load.
        if (isLoggedIn && !_initialLoadCompleted) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }
        if (_controller.errorMessage != null) {
          final errorView = DictionaryErrorState(
            errorMessage: isOnline
                ? _controller.errorMessage!
                : l10n.offlinePlaceholderTitle,
            offlineDetailMessage:
                isOnline ? null : l10n.offlineReconnectAndRetry,
            onRetry: _controller.refresh,
            isOffline: !isOnline,
            retryLabel: l10n.commonRetry,
          );
          if (widget.compactHubLayout) {
            return errorView;
          }
          return Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ScreenHeader(
                  title: l10n.navDictionary,
                  description: l10n.dictionaryScreenDescription,
                  icon: Icons.book_rounded,
                ),
                Expanded(child: errorView),
              ],
            ),
          );
        }

        final compact = widget.compactHubLayout;
        if (widget.isCurrentTab &&
            !_controller.isLoading &&
            !_controller.isRefreshing &&
            _initialLoadCompleted &&
            _controller.errorMessage == null) {
          StartupTrace.mark('dictionary_first_interactive');
        }
        if (compact) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _syncFilteredCardCountNotifier();
          });
        }
        return DictionaryScreenBody(
          scrollController: _scrollController,
          scaffoldKey: _scaffoldKey,
          controller: _controller,
          languageVisibilityManager: _languageVisibilityManager,
          isLoadingExport: _isLoadingExport,
          filterButtonKey: _filterButtonKey,
          tutorialFirstCardKey: _tutorialFirstCardKey,
          tutorialConceptInfoKey: _tutorialConceptInfoKey,
          tutorialLemmasKey: _tutorialLemmasKey,
          tutorialExportKey: _tutorialExportKey,
          phraseCountText: isLoggedIn ? _buildPhraseCountText() : '',
          isLoggedIn: isLoggedIn,
          onRefresh: _onDictionaryRefresh,
          onFilterPressed: isLoggedIn ? () => showFilteringMenu(context) : null,
          onExportPressed: isLoggedIn && isOnline
              ? () => _exportHelper.showExportDrawer()
              : null,
          onStartTutorial: compact ? () {} : _startDictionaryTutorial,
          onNavigateToProfile: widget.onNavigateToProfile,
          compactHubLayout: compact,
          showLanguageSwitchIndicator: _isLanguageSwitchInProgress,
          displayItemsOverride: compact ? _hubDisplayItems() : mergedItems,
          fabOpacity: _suppressGenerateFabDuringSwitch
              ? 0.0
              : (_isDictionaryScrolling ? 0.5 : 1.0),
          onScrollActivityChanged: (isScrolling) {
            if (!mounted || _isDictionaryScrolling == isScrolling) return;
            setState(() => _isDictionaryScrolling = isScrolling);
          },
          flashcardsTestingMode: _cardsTestingLayout,
          onFlashcardStackModePressed:
              compact && isLoggedIn ? _toggleCardsFlashcardTestingMode : null,
          itemBuilder: (item, _) => _buildDictionaryItem(
                item,
                isTutorialAnchor: _isFirstHubListItem(item),
              ),
        );
      },
    );
  }

  Widget _buildDictionaryItem(
    PairedDictionaryItem item, {
    bool isTutorialAnchor = false,
  }) {
    final processingStore = context.watch<CardProcessingStore>();
    final isDummyItem = item.conceptId == 0;
    final isPendingItem = processingStore.isPendingPlaceholder(item.conceptId);
    final effectiveSourceCode = _isLanguageSwitchInProgress
        ? (_frozenSourceLanguageCode ?? _controller.sourceLanguageCode)
        : _controller.sourceLanguageCode;
    final effectiveTargetCode = _isLanguageSwitchInProgress
        ? (_frozenTargetLanguageCode ?? _controller.targetLanguageCode)
        : _controller.targetLanguageCode;
    final effectiveLanguageVisibility = _isLanguageSwitchInProgress
        ? (_frozenLanguageVisibility ??
            _languageVisibilityManager.languageVisibility)
        : _languageVisibilityManager.languageVisibility;
    final effectiveLanguagesToShow = _isLanguageSwitchInProgress
        ? (_frozenLanguagesToShow ?? _languageVisibilityManager.languagesToShow)
        : _languageVisibilityManager.languagesToShow;
    final effectiveAllItems = _mergedDisplayItems(processingStore);
    final effectiveLearningScriptCodes = _isLanguageSwitchInProgress
        ? _frozenEffectiveLearningScriptCodes
        : _controller.getEffectiveLearningScriptCodes();
    final uid = _controller.currentUser?.id;
    final l10n = AppLocalizations.of(context)!;
    final showLongPress = !isDummyItem && !isPendingItem && uid != null;
    final editEnabled = showLongPress &&
        userCanEditConcept(
          item,
          uid,
          _allTopics,
          isAdmin: _controller.currentUser?.isAdmin == true,
        );
    final learnAvail = learnCardAvailability(
      item: item,
      currentUserId: uid,
      learningLanguageCode: _controller.targetLanguageCode,
    );
    final learnEnabled = showLongPress;
    final reportEnabled = showLongPress;
    final languagesWithGender = _allLanguages
        .where((language) => language.hasGender)
        .map((language) => language.code.toLowerCase())
        .toSet();
    final languagesWithMultipleArticles = _allLanguages
        .where((language) => language.hasMultipleArticles)
        .map((language) => language.code.toLowerCase())
        .toSet();
    final testingActive =
        widget.compactHubLayout && _cardsTestingLayout && !isDummyItem;
    final facePair = isDummyItem
        ? DictionaryFlashcardFacePair.learning
        : (testingActive
            ? DictionaryFlashcardFacePair.testing
            : DictionaryFlashcardFacePair.learning);
    final languagesToShowResolved = isDummyItem
        ? ['en', 'it'] // Dummy: hardcoded English and Italian lemmas
        : (effectiveLanguagesToShow.isNotEmpty
            ? _orderedLanguagesForHubItem(
                base: effectiveLanguagesToShow,
                testingMode: testingActive,
                sourceCode: effectiveSourceCode,
                targetCode: effectiveTargetCode,
              )
            : item.cards.map((c) => c.languageCode).toList());

    final topInsetIds = _hubTopInsetConceptIds();
    final useTopInset = topInsetIds.contains(item.conceptId);
    final rowPadding = dictionaryCardOuterPadding(isFirstCard: useTopInset);
    final isLemmaGenerationInProgress =
        processingStore.isBeingProcessed(item.conceptId);

    final card = DictionaryItemWidget(
      key: ValueKey<String>(
        'dict_item_${item.conceptId}_${widget.compactHubLayout}',
      ),
      item: item,
      sourceLanguageCode: effectiveSourceCode,
      targetLanguageCode: effectiveTargetCode,
      enabledLearningScriptCodes: effectiveLearningScriptCodes,
      languagesWithGender: languagesWithGender,
      languagesWithMultipleArticles: languagesWithMultipleArticles,
      languageVisibility: isDummyItem
          ? <String, bool>{} // Dummy: show both EN and IT, no visibility filter
          : effectiveLanguageVisibility,
      languagesToShow: languagesToShowResolved,
      showImage: true,
      showConceptInfo: true,
      showActionButtons: !isDummyItem && !isPendingItem,
      showTopicIconsInCenteredMetadata: widget.compactHubLayout,
      allItems: effectiveAllItems,
      onTap: null,
      onTopicTap: _handleDictionaryItemTopicTap,
      showLongPressActions: showLongPress,
      editEnabled: editEnabled,
      editDisabledMessage:
          editEnabled ? '' : l10n.dictionaryLongPressEditDisabled,
      onEditPressed: () => _handlersHelper.handleEdit(item, null),
      learnEnabled: learnEnabled,
      learnDisabledMessage: learnCardDisabledMessage(l10n, learnAvail),
      onLearnPressed: () => SingleConceptLessonNotifier().request(
            item.conceptId,
            context: context,
          ),
      onLearnBlockedMessage: () => _learnBlockedMessage(item),
      reportEnabled: reportEnabled,
      reportDisabledMessage: l10n.dictionaryLongPressReportDisabled,
      onReportPressed: () => showReportContentDrawer(context, item: item),
      onDelete: isDummyItem ? null : () => _handlersHelper.handleDelete(item),
      onItemUpdated:
          isDummyItem ? null : (updatedItem) => _handleItemUpdated(updatedItem),
      onGenerateMissingLemma:
          isDummyItem ? null : _handleGenerateMissingLemmaForLanguage,
      currentUserId: _controller.currentUser?.id,
      tutorialCardKey: isTutorialAnchor ? _tutorialFirstCardKey : null,
      tutorialConceptInfoKey:
          isTutorialAnchor ? _tutorialConceptInfoKey : null,
      tutorialLemmasKey: isTutorialAnchor ? _tutorialLemmasKey : null,
      useHubScrollableFaces: !isDummyItem,
      flashcardFacePair: facePair,
      enableHorizontalFlipDrag: false,
      onRefreshConcept: isDummyItem || isPendingItem
          ? null
          : _controller.refreshConceptItem,
      isLemmaGenerationInProgress: isLemmaGenerationInProgress,
      cardOuterPaddingOverride: EdgeInsets.zero,
    );

    if (isDummyItem) {
      return Padding(padding: rowPadding, child: card);
    }

    return DictionarySwipeableListItem(
      key: ValueKey<String>(
        'dict_row_${item.conceptId}_top$useTopInset',
      ),
      rowPadding: rowPadding,
      onDismissStarted: _isFirstHubListItem(item)
          ? () {
              if (!mounted) return;
              _hubPromotingTopInsetAfterConceptId = item.conceptId;
              _notifyHubListSpacingChanged();
            }
          : null,
      onRemoved: () {
        if (!mounted) return;
        _uiDismissedConceptIds.add(item.conceptId);
        _hubPromotingTopInsetAfterConceptId = null;
        _notifyHubListSpacingChanged();
      },
      child: card,
    );
  }

  Future<String?> _learnBlockedMessage(PairedDictionaryItem item) async {
    final user = _controller.currentUser;
    final learningCode =
        (_controller.targetLanguageCode ?? '').trim().toLowerCase();
    if (user == null || learningCode.isEmpty) return null;
    return learnBlockedMessageForNewCard(
      context: context,
      user: user,
      learningLanguageCode: learningCode,
      conceptId: item.conceptId,
    );
  }

  Future<void> _handleGenerateMissingLemmaForLanguage(
    int conceptId,
    String languageCode,
  ) async {
    await generateMissingLemmaForLanguage(
      context,
      conceptId: conceptId,
      languageCode: languageCode,
      refreshConcept: _controller.refreshConceptItem,
    );
  }

  void _handleDictionaryItemTopicTap(Map<String, dynamic> topicData) {
    final currentUser = _controller.currentUser;
    if (currentUser == null) return;
    final topicId = topicData['id'] as int?;
    if (topicId == null) return;
    final topic = _allTopics.cast<Topic?>().firstWhere(
          (t) => t?.id == topicId,
          orElse: () => null,
        );
    if (topic == null) return;
    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: currentUser,
    );
  }

  String _buildPhraseCountText() {
    final l10n = AppLocalizations.of(context)!;
    final totalConcepts = _controller.totalConceptCount ?? 0;
    final filteredLemmas = _controller.totalItems;
    final conceptLabel = totalConcepts == 1
        ? l10n.dictionaryConceptSingular
        : l10n.dictionaryConceptPlural;
    return '$totalConcepts $conceptLabel • $filteredLemmas ${l10n.dictionaryFilteredLabel}';
  }
}

class _HubListSpacingNotifier extends ChangeNotifier {
  void ping() => notifyListeners();
}
