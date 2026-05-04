part of 'dictionary_screen.dart';

class DictionaryScreenState extends State<DictionaryScreen> {
  late final DictionaryController _controller;
  late final CardGenerationState _cardGenerationState;
  late final LanguageVisibilityManager _languageVisibilityManager;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _tutorialFirstCardKey = GlobalKey();
  final GlobalKey _tutorialConceptInfoKey = GlobalKey();
  final GlobalKey _tutorialLemmasKey = GlobalKey();
  final GlobalKey _tutorialGenerateKey = GlobalKey();
  final GlobalKey _tutorialExportKey = GlobalKey();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<VisibilityOptionsContentState> _visibilityContentKey =
      GlobalKey<VisibilityOptionsContentState>();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;
  Timer? _scrollDebounceTimer;
  Timer? _topicsDebounceTimer;
  Timer? _generatePreviewDebounceTimer;
  static const Duration _generatePreviewDebounceDuration =
      Duration(milliseconds: 400);

  // Filter state
  List<Language> _allLanguages = [];
  List<Topic> _allTopics = [];
  bool _isLoadingTopics = false;
  bool _isLoadingConcepts = false; // Loading state for the button
  bool _isLoadingExport = false; // Loading state for export

  // Track previous user ID to detect login
  int? _previousUserId;
  // Track previous user languages to detect when native/learning are changed in settings
  String? _previousLangNative;
  String? _previousLangLearning;
  Set<int>? _previousTopicIds;

  // Track if we need to reset visibility on login (in case languages load after login)
  bool _needsResetOnLogin = false;

  /// Count of cards that are (1) owned by the logged-in user and (2) match current filters.
  /// Used to show generate FAB only when this count is > 0.
  int? _generatePreviewCardCount;
  bool _hasFetchedGeneratePreview = false;
  bool _hasPerformedInitialLoad = false;

  /// True only after the initial load started in _performInitialLoad has completed (success or error).
  /// Until then we show empty/loading so we never display items from any other load.
  bool _initialLoadCompleted = false;
  bool _isDictionaryScrolling = false;
  bool _isLanguageSwitchInProgress = false;
  int _activeLanguageSwitchToken = 0;
  List<PairedDictionaryItem>? _frozenLanguageSwitchItems;
  List<String>? _frozenLanguagesToShow;
  Map<String, bool>? _frozenLanguageVisibility;
  String? _frozenSourceLanguageCode;
  String? _frozenTargetLanguageCode;
  List<String>? _frozenEffectiveLearningScriptCodes;
  bool _suppressGenerateFabDuringSwitch = false;

  /// Cards hub only: testing stack (reproduction front / immersion back) vs learning.
  bool _cardsTestingLayout = false;
  final CardsFlashcardPrefsStore _cardsFlashcardPrefsStore =
      CardsFlashcardPrefsStore();
  final GlobalKey _filterButtonKey = GlobalKey();
  final CardsFilterSheetPrefsStore _cardsFilterPrefsStore =
      CardsFilterSheetPrefsStore();
  /// `"$userId|$targetLanguageCode"` after cards filter prefs were applied for this session.
  String? _cardsFilterPrefsAppliedKey;

  // Helper instances
  late final DictionaryScreenDataHelper _dataHelper;
  late final DictionaryScreenExportHelper _exportHelper;
  late final DictionaryScreenGenerateLemmaHelper _generateLemmaHelper;
  late final DictionaryGenerationLifecycleHelper _generationLifecycleHelper;
  late final DictionaryScreenHandlersHelper _handlersHelper;

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    _controller = DictionaryController(authProvider);
    _cardGenerationState = CardGenerationState();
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

    _generateLemmaHelper = DictionaryScreenGenerateLemmaHelper(
      controller: _controller,
      languageVisibilityManager: _languageVisibilityManager,
      cardGenerationState: _cardGenerationState,
      getIsLoadingConcepts: () => _isLoadingConcepts,
      setIsLoadingConcepts: (value) =>
          setState(() => _isLoadingConcepts = value),
      context: context,
      mounted: () => mounted,
      setState: () => setState(() {}),
      onCardGenerationComplete: _onCardGenerationComplete,
    );
    _generationLifecycleHelper = DictionaryGenerationLifecycleHelper(
      cardGenerationState: _cardGenerationState,
      isMounted: () => mounted,
      store: Provider.of<CardProcessingStore>(context, listen: false),
      onCardGenerationComplete: _onCardGenerationComplete,
      onUiStateChanged: () => setState(() {}),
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

    // Refetch generate count when filters change so FAB visibility stays in sync (own cards + current filters).
    _controller.addListener(_onControllerChangedForGenerateCount);

    // Initial data load is deferred until the tab is first shown (see build() when isCurrentTab && !_hasPerformedInitialLoad).

    _scrollController.addListener(_onScroll);

    // Listen to provider changes
    authProvider.addListener(_onAuthChanged);
    topicsProvider.addListener(_onTopicsChanged);
    languagesProvider.addListener(_onLanguagesChanged);
    UserCardsDataRefreshNotifier().addListener(_onUserCardsDataRefresh);

    // Listen to controller changes to update language visibility when user loads
    _controller.addListener(_onControllerChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_reloadCardsFlashcardTestingPref());
    });

    // Listen to lemma generation state changes
    _cardGenerationState.addListener(() {
      if (mounted) setState(() {});
    });

    // Card generation task state load is done in _performInitialLoad() when tab is first shown.
  }

  /// Runs the first-time data load (dictionary, languages, topics, card generation state). Called when the tab becomes current.
  void _performInitialLoad() {
    if (!mounted) return;
    // Clear any items loaded in background (e.g. from topics-changed before tab was shown) so we never show wrong cards first.
    _controller.prepareForFirstDisplay();
    _controller.beginInitialization();
    _dataHelper.loadLanguages();
    _dataHelper.loadTopics();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.topicId != null) {
          _controller.batchUpdateFilters(
            topicIds: {widget.topicId!},
            showLemmasWithoutTopic: false,
          );
        }
        _controller.initialize(onFirstLoadComplete: () {
          if (mounted) setState(() => _initialLoadCompleted = true);
        });
        _controller.endInitialization();
        if (mounted) setState(() {});
        if (widget.topicId == null) {
          unawaited(_ensureCardsFilterSheetPrefsApplied());
        }
      });
    });
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUserId = authProvider.currentUser?.id;
    unawaited(
      _generationLifecycleHelper.attachAndResume(
        currentUserId,
        refreshUiAfterAttach: false,
      ),
    );
  }

  void _onControllerChanged() {
    _dataHelper.handleControllerChanged(_allLanguages, _needsResetOnLogin);
    // Clear the flag after handling
    if (_needsResetOnLogin) {
      _needsResetOnLogin = false;
    }
    unawaited(FilterSheetResourceCache.instance
        .prefetchLanguageScripts(_controller.targetLanguageCode));
    final nativeCode = Provider.of<AuthProvider>(context, listen: false)
        .currentUser
        ?.langNative;
    unawaited(
        FilterSheetResourceCache.instance.prefetchLanguageScripts(nativeCode));
    _syncFilteredCardCountNotifier();
  }

  void _updateDictionaryScreenState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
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

  /// Refetch generate count when controller state changes (e.g. filters, load completed) so FAB reflects own cards matching current filters.
  /// Debounced so many notifies in a short time result in a single API call.
  void _onControllerChangedForGenerateCount() {
    if (!_hasFetchedGeneratePreview || _controller.isLoading || !mounted)
      return;
    _generatePreviewDebounceTimer?.cancel();
    _generatePreviewDebounceTimer = Timer(_generatePreviewDebounceDuration, () {
      _generatePreviewDebounceTimer = null;
      if (!mounted) return;
      _refetchGeneratePreviewCount();
    });
  }

  void _onAuthChanged() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    final currentUserId = currentUser?.id;

    // Detect login (was null, now not null)
    final wasLoggedOut = _previousUserId == null;
    final isNowLoggedIn = currentUserId != null;
    final userSwitched = _previousUserId != null &&
        currentUserId != null &&
        _previousUserId != currentUserId;

    if (!isNowLoggedIn) {
      // User logged out: clear generation state so next user doesn't see it
      _cardGenerationState.dismissProgress();
      Provider.of<CardProcessingStore>(context, listen: false)
          .setCurrentlyGeneratingConceptId(null);
      _needsResetOnLogin = false;
      _cardsFilterPrefsAppliedKey = null;
    } else if (userSwitched) {
      // User switched: clear current display and load the new user's task if any
      _cardGenerationState.dismissProgress();
      Provider.of<CardProcessingStore>(context, listen: false)
          .setCurrentlyGeneratingConceptId(null);
      _attachGenerationStateAndResumeIfNeeded(currentUserId);
      _cardsFilterPrefsAppliedKey = null;
    }

    // If user just logged in (including same user after logout), load their generation state so progress shows in drawer
    if (wasLoggedOut && isNowLoggedIn) {
      _attachGenerationStateAndResumeIfNeeded(currentUserId);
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
        _controller.setVisibleLanguageCodes(visibleCodes);
        _controller.setLanguageCodes(visibleCodes);
        _needsResetOnLogin = false;
      } else {
        _needsResetOnLogin = true;
      }
    }

    // If same user changed native/learning language in settings, update dictionary visibility and refresh
    final sameUser = currentUserId != null && currentUserId == _previousUserId;
    final languagesChanged = sameUser &&
        (currentUser?.langNative != _previousLangNative ||
            currentUser?.langLearning != _previousLangLearning);
    bool didHandleLanguageSwitch = false;
    if (isNowLoggedIn && languagesChanged) {
      _cardsFilterPrefsAppliedKey = null;
      final visibleCodes = _buildVisibleCodesForUser(currentUser);
      if (visibleCodes.isNotEmpty) {
        didHandleLanguageSwitch = true;
        unawaited(_runAtomicLanguageSwitch(
          switchToken: ++_activeLanguageSwitchToken,
          frozenSourceCode: _previousLangNative,
          frozenTargetCode: _previousLangLearning,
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
      _dataHelper.loadTopics();
    }
    final shouldRefreshNow = widget.isCurrentTab || widget.forceInitialLoad;
    if (shouldRefreshNow && !didHandleLanguageSwitch) {
      _controller.refresh();
    }
    if (mounted) {
      setState(() {});
    }
    unawaited(_reloadCardsFlashcardTestingPref());
    if (mounted &&
        isNowLoggedIn &&
        widget.topicId == null &&
        (wasLoggedOut || userSwitched)) {
      unawaited(_ensureCardsFilterSheetPrefsApplied());
    }
  }

  String? _cardsPrefsSessionKey() {
    final u = _controller.currentUser?.id;
    final lang = _controller.targetLanguageCode?.trim();
    if (u == null || lang == null || lang.isEmpty) return null;
    return '$u|$lang';
  }

  Future<void> _persistCardsFilterPrefs() async {
    final user = _controller.currentUser;
    final lang = _controller.targetLanguageCode?.trim();
    final topics = _allTopics;
    if (user == null || lang == null || lang.isEmpty || topics.isEmpty) {
      return;
    }
    final snapshot = ConceptFilterSheetPrefs.snapshot(
      selectedTopicIds: Set<int>.from(_controller.selectedTopicIds),
      allAvailableTopicIds: topics.map((t) => t.id).toSet(),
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
    await _cardsFilterPrefsStore.save(
      userId: user.id,
      learningLanguageCode: lang,
      prefs: snapshot,
    );
  }

  Future<void> _ensureCardsFilterSheetPrefsApplied() async {
    if (widget.topicId != null) return;
    final sessionKey = _cardsPrefsSessionKey();
    if (sessionKey == null) return;
    if (_cardsFilterPrefsAppliedKey == sessionKey) return;
    final allTopicIds = _allTopics.map((t) => t.id).toSet();
    if (allTopicIds.isEmpty) return;

    final user = _controller.currentUser;
    final lang = _controller.targetLanguageCode?.trim();
    if (user == null || lang == null || lang.isEmpty) return;

    final prefs = await _cardsFilterPrefsStore.load(user.id, lang);
    if (!mounted) return;
    if (_cardsPrefsSessionKey() != sessionKey) return;

    if (prefs == null) {
      _cardsFilterPrefsAppliedKey = sessionKey;
      if (mounted) setState(() {});
      return;
    }

    final Set<int> topicIdsToApply;
    if (prefs.topicMode == ConceptTopicFilterMode.all) {
      topicIdsToApply = allTopicIds;
    } else {
      final intersect = prefs.topicIds.intersection(allTopicIds);
      topicIdsToApply = intersect.isEmpty ? allTopicIds : intersect;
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
      learningScriptCodes: Set<String>.from(prefs.learningScriptCodes),
    );
    _cardsFilterPrefsAppliedKey = sessionKey;
    if (mounted) setState(() {});
  }

  Future<void> _reloadCardsFlashcardTestingPref() async {
    if (!widget.compactHubLayout) return;
    final auth = Provider.of<AuthProvider>(context, listen: false).currentUser;
    final v = await _cardsFlashcardPrefsStore.loadTestingMode(
      userId: auth?.id,
      learningLanguageCode: auth?.langLearning,
    );
    if (!mounted) return;
    if (v != _cardsTestingLayout) {
      setState(() => _cardsTestingLayout = v);
    }
  }

  Future<void> _toggleCardsFlashcardTestingMode() async {
    final auth = Provider.of<AuthProvider>(context, listen: false).currentUser;
    final uid = auth?.id;
    final langLearning = auth?.langLearning?.trim();
    if (uid == null || langLearning == null || langLearning.isEmpty) return;
    final next = !_cardsTestingLayout;
    setState(() => _cardsTestingLayout = next);
    await _cardsFlashcardPrefsStore.saveTestingMode(
      userId: uid,
      learningLanguageCode: langLearning,
      testing: next,
    );
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    AppSnackbar.showNeutral(
      context,
      next
          ? l10n.dictionaryCardsSnackbarReproductionMode
          : l10n.dictionaryCardsSnackbarComprehensionMode,
      dictionaryHubFabLayout: true,
      duration: const Duration(seconds: 1),
    );
  }

  List<String> _orderedLanguagesForHubItem({
    required List<String> base,
    required bool testingMode,
    required String? sourceCode,
    required String? targetCode,
  }) {
    if (!testingMode) return base;
    final nn = sourceCode?.trim().toLowerCase();
    final nl = targetCode?.trim().toLowerCase();
    if (nn == null || nl == null || nn.isEmpty || nl.isEmpty || nn == nl) {
      return base;
    }
    String? nativeRaw;
    String? learnRaw;
    for (final entry in base) {
      final t = entry.trim().toLowerCase();
      if (t == nn) nativeRaw = entry.trim();
      if (t == nl) learnRaw = entry.trim();
    }
    if (nativeRaw == null || learnRaw == null) return base;
    return [learnRaw, nativeRaw];
  }

  void _onTopicsChanged() {
    if (_isLanguageSwitchInProgress) return;
    // Sync topic filter from provider only; do not full-refresh dictionary (reduces API storm on app start).
    // User can pull-to-refresh to refetch dictionary when needed.
    _topicsDebounceTimer?.cancel();
    _topicsDebounceTimer = Timer(const Duration(milliseconds: 400), () {
      _topicsDebounceTimer = null;
      if (!mounted) return;
      final topicsProvider =
          Provider.of<TopicsProvider>(context, listen: false);
      final currentTopicIds = topicsProvider.topics.map((t) => t.id).toSet();
      final topicsChanged =
          _previousTopicIds != null && _previousTopicIds != currentTopicIds;
      _previousTopicIds = currentTopicIds;
      _dataHelper.loadTopics();
      if (topicsChanged &&
          widget.isCurrentTab &&
          _controller.currentUser != null &&
          !_controller.isLoading) {
        _controller.refresh();
      }
      if (mounted) setState(() {});
      if (_controller.currentUser != null && widget.topicId == null) {
        unawaited(_ensureCardsFilterSheetPrefsApplied());
      }
    });
  }

  void _onLanguagesChanged() {
    // Update languages when provider changes
    _dataHelper.loadLanguages();
  }

  void _onUserCardsDataRefresh() {
    if (!mounted) return;
    if (_controller.currentUser == null) return;
    if (!_initialLoadCompleted) return;
    unawaited(_controller.refresh());
  }

  @override
  void dispose() {
    _removeTutorialOverlay();
    _scrollDebounceTimer?.cancel();
    _topicsDebounceTimer?.cancel();
    _generatePreviewDebounceTimer?.cancel();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    authProvider.removeListener(_onAuthChanged);
    topicsProvider.removeListener(_onTopicsChanged);
    languagesProvider.removeListener(_onLanguagesChanged);
    UserCardsDataRefreshNotifier().removeListener(_onUserCardsDataRefresh);
    _controller.removeListener(_onControllerChanged);
    _controller.removeListener(_onControllerChangedForGenerateCount);
    _cardGenerationState.dispose();
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Loads existing generation state for [currentUserId], reattaches polling, and resumes executeTask if a run is in progress.
  void _attachGenerationStateAndResumeIfNeeded(int? currentUserId) {
    unawaited(
      _generationLifecycleHelper.attachAndResume(
        currentUserId,
        refreshUiAfterAttach: true,
      ),
    );
  }

  void _onCardGenerationComplete() {
    Provider.of<CardProcessingStore>(context, listen: false)
        .setCurrentlyGeneratingConceptId(null);
    if (!_cardGenerationState.isCancelled) {
      final cardsProcessed = _cardGenerationState.conceptsProcessed;
      _addBatchCompleteNotification(cardsProcessed);
      // Create dedicated batch_ready record in user_notification when the whole batch is done
      if (cardsProcessed > 0) {
        NotificationsService.ensureBatchReady(cardsProcessed).then((_) {
          if (mounted) {
            final uid =
                Provider.of<AuthProvider>(context, listen: false).currentUser?.id;
            Provider.of<UserNotificationStore>(context, listen: false)
                .refreshInBackground(authenticatedUserId: uid);
          }
        });
      } else {
        final uid =
            Provider.of<AuthProvider>(context, listen: false).currentUser?.id;
        Provider.of<UserNotificationStore>(context, listen: false)
            .refreshInBackground(authenticatedUserId: uid);
      }
    }
    // Refresh dictionary to show new cards
    _controller.refresh();
    _cardGenerationState.clearCurrentConcept();
  }

  void _addBatchCompleteNotification(int cardsProcessed) {
    // Server creates batch_ready notification; refresh so bell shows it.
    final uid = Provider.of<AuthProvider>(context, listen: false).currentUser?.id;
    Provider.of<UserNotificationStore>(context, listen: false)
        .refreshInBackground(authenticatedUserId: uid);
  }

  // Open generate lemmas drawer
  void openGenerateLemmasDrawer(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = Provider.of<ConnectivityProvider>(context, listen: false)
        .isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    final visibleLanguages =
        _languageVisibilityManager.getVisibleLanguageCodes();

    if (visibleLanguages.isEmpty) {
      AppSnackbar.showError(
          context, 'Please select at least one visible language');
      return;
    }

    showGenerateLemmasDrawer(
      context: context,
      cardGenerationState: _cardGenerationState,
      onConfirmGenerate: () => _generateLemmaHelper.handleGenerateLemmas(),
      visibleLanguageCodes: visibleLanguages,
      getRemainingToday: () async {
        final quota = await ConceptService.getDailyQuota();
        final data = quota['data'] as Map<String, dynamic>?;
        return data?['remaining_today'] as int?;
      },
      getConceptsToGeneratePreview: () =>
          _generateLemmaHelper.getConceptsToGeneratePreview(),
      onCancel: () => _cardGenerationState.handleCancel(
          Provider.of<AuthProvider>(context, listen: false).currentUser?.id),
    );
  }

  Future<void> _handleItemUpdated(PairedDictionaryItem item) async {
    // Refresh only the edited concept item to avoid rebuilding the full list.
    await _controller.refreshConceptItem(item.conceptId);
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
      onApplied: _persistCardsFilterPrefs,
    );
  }

  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startDictionaryTutorial() {
    _tutorialStep = 0;
    _showTutorialStep();
  }

  /// Starts the dictionary cards / FAB tutorial (used by Cards hub info button).
  void startDictionaryTutorial() => _startDictionaryTutorial();

  TutorialStepConfig _buildTutorialSteps() {
    // Built fresh each time so we reflect current state (e.g. FABs visible).
    // Inflate amounts: smaller for FABs (0) so highlight is tight; 8 for card areas.
    final l10n = AppLocalizations.of(context)!;
    final hasCards = _controller.filteredItems.isNotEmpty;
    final showGenerate =
        _generatePreviewCardCount != null && _generatePreviewCardCount! > 0;
    final keys = <GlobalKey>[];
    final messages = <String>[
      l10n.dictionaryTutorialIntro,
    ];
    final inflates = <double>[];
    if (hasCards) {
      keys.addAll([_tutorialConceptInfoKey, _tutorialLemmasKey]);
      messages.addAll([
        l10n.dictionaryTutorialImageCaption,
        l10n.dictionaryTutorialGenerated,
      ]);
      inflates.addAll([8.0, 8.0]);
    }
    if (showGenerate) {
      keys.add(_tutorialGenerateKey);
      messages.add(l10n.dictionaryTutorialGenerate);
      inflates.add(0.0);
    }
    keys.add(_filterButtonKey);
    messages.add(l10n.dictionaryTutorialFilter);
    inflates.add(0.0);
    return TutorialStepConfig(
        messages: messages, keys: keys, inflates: inflates);
  }

  void _showTutorialStep() {
    _removeTutorialOverlay();
    final config = _buildTutorialSteps();
    if (config.messages.isEmpty) return;
    final step = _tutorialStep.clamp(0, config.stepCount - 1);
    _tutorialStep = step;
    if (step >= config.stepCount) return;
    final overlay = Overlay.of(context);
    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: step,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        setState(() {
          _tutorialStep = newStep;
          _showTutorialStep();
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }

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

  /// Refetches generate preview count (e.g. after language visibility changes) so FAB visibility updates.
  Future<void> _refetchGeneratePreviewCount() async {
    final visibleLanguages =
        _languageVisibilityManager.getVisibleLanguageCodes();
    if (!mounted) return;
    if (visibleLanguages.isEmpty) {
      setState(() => _generatePreviewCardCount = 0);
      return;
    }
    final preview = await _generateLemmaHelper.getConceptsToGeneratePreview();
    if (!mounted) return;
    final v = preview?['cardCount'];
    final count = v is int ? v : (v is num ? v.toInt() : 0);
    setState(() => _generatePreviewCardCount = count);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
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
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final isLoggedIn = _controller.currentUser != null;
        // When logged out, show body immediately with dummy card (no loading).
        // When logged in, show empty/loading until OUR initial load has completed; never show items from any other load.
        if (isLoggedIn && !_initialLoadCompleted) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }
        // One-time fetch of generate preview count for FAB visibility
        if (!_hasFetchedGeneratePreview) {
          _hasFetchedGeneratePreview = true;
          final visibleLanguages =
              _languageVisibilityManager.getVisibleLanguageCodes();
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!mounted) return;
            if (visibleLanguages.isEmpty) {
              setState(() => _generatePreviewCardCount = 0);
              return;
            }
            final preview =
                await _generateLemmaHelper.getConceptsToGeneratePreview();
            if (!mounted) return;
            final v = preview?['cardCount'];
            final count = v is int ? v : (v is num ? v.toInt() : 0);
            setState(() => _generatePreviewCardCount = count);
          });
        }

        if (_controller.errorMessage != null) {
          final errorView = DictionaryErrorState(
            errorMessage:
                isOnline ? _controller.errorMessage! : l10n.offlinePlaceholderTitle,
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
          generatePreviewCardCount: _generatePreviewCardCount,
          isLoadingConcepts: _isLoadingConcepts,
          isLoadingExport: _isLoadingExport,
          filterButtonKey: _filterButtonKey,
          tutorialFirstCardKey: _tutorialFirstCardKey,
          tutorialConceptInfoKey: _tutorialConceptInfoKey,
          tutorialLemmasKey: _tutorialLemmasKey,
          tutorialGenerateKey: _tutorialGenerateKey,
          tutorialExportKey: _tutorialExportKey,
          phraseCountText: isLoggedIn ? _buildPhraseCountText() : '',
          isLoggedIn: isLoggedIn,
          onRefresh: _controller.refresh,
          onFilterPressed: isLoggedIn
              ? () => showFilteringMenu(context)
              : null,
          onGeneratePressed:
              isOnline ? () => openGenerateLemmasDrawer(context) : null,
          onExportPressed: isLoggedIn && isOnline
              ? () => _exportHelper.showExportDrawer()
              : null,
          onStartTutorial: compact ? () {} : _startDictionaryTutorial,
          onNavigateToProfile: widget.onNavigateToProfile,
          compactHubLayout: compact,
          showLanguageSwitchIndicator: _isLanguageSwitchInProgress,
          suppressGenerateFab: _suppressGenerateFabDuringSwitch,
          displayItemsOverride: _isLanguageSwitchInProgress
              ? _frozenLanguageSwitchItems
              : null,
          fabOpacity: _isDictionaryScrolling ? 0.5 : 1.0,
          onScrollActivityChanged: (isScrolling) {
            if (!mounted || _isDictionaryScrolling == isScrolling) return;
            setState(() => _isDictionaryScrolling = isScrolling);
          },
          flashcardsTestingMode: _cardsTestingLayout,
          onFlashcardStackModePressed:
              compact && isLoggedIn ? _toggleCardsFlashcardTestingMode : null,
          itemBuilder: (item, isFirstCard) =>
              _buildDictionaryItem(item, isFirstCard: isFirstCard),
        );
      },
    );
  }

  Widget _buildDictionaryItem(PairedDictionaryItem item,
      {bool isFirstCard = false}) {
    final isDummyItem = item.conceptId == 0;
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
    final effectiveAllItems = _isLanguageSwitchInProgress
        ? (_frozenLanguageSwitchItems ?? _controller.filteredItems)
        : _controller.filteredItems;
    final effectiveLearningScriptCodes = _isLanguageSwitchInProgress
        ? _frozenEffectiveLearningScriptCodes
        : _controller.getEffectiveLearningScriptCodes();
    final uid = _controller.currentUser?.id;
    final l10n = AppLocalizations.of(context)!;
    final showLongPress = !isDummyItem && uid != null;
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
    final learnEnabled = learnAvail == LearnCardAvailability.available;
    final reportEnabled =
        showLongPress && _dictionaryItemCanReport(item);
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

    return DictionaryItemWidget(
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
      showActionButtons: !isDummyItem,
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
      onLearnPressed: () =>
          SingleConceptLessonNotifier().request(item.conceptId),
      reportEnabled: reportEnabled,
      reportDisabledMessage: l10n.dictionaryLongPressReportDisabled,
      onReportPressed: () => showReportContentDrawer(context, item: item),
      onDelete: isDummyItem ? null : () => _handlersHelper.handleDelete(item),
      onItemUpdated:
          isDummyItem ? null : (updatedItem) => _handleItemUpdated(updatedItem),
      onGenerateMissingLemma:
          isDummyItem ? null : _handleGenerateMissingLemmaForLanguage,
      currentUserId: _controller.currentUser?.id,
      tutorialCardKey: isFirstCard ? _tutorialFirstCardKey : null,
      tutorialConceptInfoKey: isFirstCard ? _tutorialConceptInfoKey : null,
      tutorialLemmasKey: isFirstCard ? _tutorialLemmasKey : null,
      useHubScrollableFaces: !isDummyItem,
      flashcardFacePair: facePair,
      onRefreshConcept:
          isDummyItem ? null : _controller.refreshConceptItem,
    );
  }

  Future<void> _handleGenerateMissingLemmaForLanguage(
    int conceptId,
    String languageCode,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = Provider.of<ConnectivityProvider>(context, listen: false)
        .isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    final normalizedLanguageCode = languageCode.trim().toLowerCase();
    if (normalizedLanguageCode.isEmpty) return;
    final quotaResult = await ConceptService.getDailyQuota();
    final remaining = (quotaResult['success'] == true && quotaResult['data'] != null)
        ? (quotaResult['data'] as Map<String, dynamic>)['remaining_today'] as int?
        : null;
    if (remaining != null && remaining <= 0) {
      if (mounted) {
        AppSnackbar.showError(context, l10n.lemmaRegenerateQuotaExceeded);
      }
      return;
    }
    final result = await FlashcardService.generateCardsForConcept(
      conceptId: conceptId,
      languages: [normalizedLanguageCode],
    );
    if (!mounted) return;
    if (result['success'] != true) {
      AppSnackbar.showError(
        context,
        l10n.lemmaRegenerateError(
          result['message'] as String? ?? 'Unknown error',
        ),
      );
      return;
    }
    await _controller.refreshConceptItem(conceptId);
    unawaited(_refetchGeneratePreviewCount());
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

  bool _dictionaryItemCanReport(PairedDictionaryItem item) {
    final s = item.sourceCard;
    final t = item.targetCard;
    if (s == null || t == null) return false;
    return s.id > 0 && t.id > 0;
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
