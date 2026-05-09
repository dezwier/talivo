part of 'dictionary_screen.dart';

class DictionaryScreenState extends State<DictionaryScreen> {
  late final DictionaryController _controller;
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
  Set<int>? _previousTopicIds;

  // Track if we need to reset visibility on login (in case languages load after login)
  bool _needsResetOnLogin = false;

  bool _hasPerformedInitialLoad = false;

  /// True only after the initial load started in _performInitialLoad has completed (success or error).
  /// Until then we show empty/loading so we never display items from any other load.
  bool _initialLoadCompleted = false;
  bool _isDictionaryScrolling = false;
  bool _isLanguageSwitchInProgress = false;
  bool _suppressGenerateFabDuringSwitch = false;
  int _activeLanguageSwitchToken = 0;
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
    UserCardsDataRefreshNotifier().addListener(_onUserCardsDataRefresh);

    // Listen to controller changes to update language visibility when user loads
    _controller.addListener(_onControllerChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_reloadCardsFlashcardTestingPref());
    });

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
    // Skip while auth is loading: [AuthProvider.updateUserLanguages] notifies twice
    // (spinner on, then off with new user) — the first would refresh with stale languages
    // before the atomic language switch runs on the second.
    if (shouldRefreshNow &&
        !didHandleLanguageSwitch &&
        !authProvider.isLoading) {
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

  void _showCardsModeFeedback(String message) {
    if (!mounted) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _cardsModeFeedbackEntry?.remove();
    _cardsModeFeedbackEntry = null;
    final theme = Theme.of(context);
    final bottom = MediaQuery.viewPaddingOf(context).bottom +
        kBottomNavigationBarHeight +
        42;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned(
        left: 16,
        right: 16,
        bottom: bottom,
        child: Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 280),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: theme.brightness == Brightness.dark
                    ? Colors.grey.shade700.withValues(alpha: 0.9)
                    : Colors.grey.shade800.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.white,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _cardsModeFeedbackEntry = entry;
    overlay.insert(entry);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (_cardsModeFeedbackEntry == entry) {
        entry.remove();
        _cardsModeFeedbackEntry = null;
      }
    });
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
    final feedbackMessage = next
        ? l10n.dictionaryCardsSnackbarReproductionMode
        : l10n.dictionaryCardsSnackbarComprehensionMode;
    _showCardsModeFeedback(feedbackMessage);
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
    UserCardsDataRefreshNotifier().removeListener(_onUserCardsDataRefresh);
    _controller.removeListener(_onControllerChanged);
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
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
          isLoadingExport: _isLoadingExport,
          filterButtonKey: _filterButtonKey,
          tutorialFirstCardKey: _tutorialFirstCardKey,
          tutorialConceptInfoKey: _tutorialConceptInfoKey,
          tutorialLemmasKey: _tutorialLemmasKey,
          tutorialExportKey: _tutorialExportKey,
          phraseCountText: isLoggedIn ? _buildPhraseCountText() : '',
          isLoggedIn: isLoggedIn,
          onRefresh: _controller.refresh,
          onFilterPressed: isLoggedIn
              ? () => showFilteringMenu(context)
              : null,
          onExportPressed: isLoggedIn && isOnline
              ? () => _exportHelper.showExportDrawer()
              : null,
          onStartTutorial: compact ? () {} : _startDictionaryTutorial,
          onNavigateToProfile: widget.onNavigateToProfile,
          compactHubLayout: compact,
          showLanguageSwitchIndicator: _isLanguageSwitchInProgress,
          displayItemsOverride: _isLanguageSwitchInProgress
              ? _frozenLanguageSwitchItems
              : null,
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
    final learnEnabled = showLongPress;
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
      onLearnPressed: () => SingleConceptLessonNotifier().request(item.conceptId),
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
      tutorialCardKey: isFirstCard ? _tutorialFirstCardKey : null,
      tutorialConceptInfoKey: isFirstCard ? _tutorialConceptInfoKey : null,
      tutorialLemmasKey: isFirstCard ? _tutorialLemmasKey : null,
      useHubScrollableFaces: !isDummyItem,
      flashcardFacePair: facePair,
      onRefreshConcept:
          isDummyItem ? null : _controller.refreshConceptItem,
    );
  }

  Future<String?> _learnBlockedMessage(PairedDictionaryItem item) async {
    final user = _controller.currentUser;
    final learningCode = (_controller.targetLanguageCode ?? '').trim().toLowerCase();
    if (user == null || learningCode.isEmpty) return null;

    final result = await LearnService.getNewCards(
      userId: user.id,
      language: learningCode,
      nativeLanguage: user.langNative,
      maxN: 1,
      includeWithUserLemma: false,
      includeWithoutUserLemma: true,
      cardMode: 'new',
      conceptId: item.conceptId,
      learningScriptCodes: null,
    );
    if (!mounted) return null;

    if (result['success'] != true) {
      return result['message'] as String? ?? 'Could not check learning status';
    }

    final concepts = result['concepts'] as List<dynamic>? ?? const [];
    if (concepts.isNotEmpty) {
      return null;
    }

    var hasMultipleScripts = false;
    try {
      final scripts = await LearnService.getLanguageScripts(
        languageCode: learningCode,
      );
      hasMultipleScripts = scripts.length >= 2;
    } catch (_) {}
    return hasMultipleScripts
        ? 'You are already learning this card (all scripts).'
        : 'You are already learning this card.';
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
