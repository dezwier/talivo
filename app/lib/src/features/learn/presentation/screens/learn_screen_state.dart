part of 'learn_screen.dart';

class LearnScreenState extends State<LearnScreen> with WidgetsBindingObserver {
  late final LearnController _controller;
  late final UserCardsDataRefreshNotifier _userCardsDataRefreshNotifier;

  /// Captured in [initState]; `dispose` cannot look providers up by context.
  late final AuthProvider _authProviderRef;
  late final TopicsProvider _topicsProviderRef;
  late final LanguagesProvider _languagesProviderRef;
  late final ConnectivityProvider _connectivityProviderRef;
  late bool _wasOnline;

  /// The decks of the screen's kind ([TopicsProvider] holds those of Words and of Phrases): every
  /// place that lists decks or falls back to all of them reads these.
  List<Topic> get _topics => topicsOfKind(_topicsProviderRef.topics, _controller.kind);
  Set<int>? _previousTopicIds;

  // Leitner distribution state
  LeitnerDistribution? _leitnerDistribution;
  bool _isLoadingLeitner = false;

  /// The bins shown are the kept ones, or none: the last load failed, or the first one has no answer
  /// yet. A rebuild does not load again; a refresh, a reconnect, the app's return and showing the
  /// tab do.
  bool _leitnerIsKept = false;

  /// The hub shows, and starts, what is on the device: there is no connection, or none that works.
  bool get _usesKept => _leitnerIsKept || !_connectivityProviderRef.isOnline;

  /// Which cards lessons and bins are for is settled; until then nothing can start.
  bool get _filtersSettled => _controller.filtersReady || _controller.filtersUnknown;

  /// The sync of the last lesson, which new counts and a lesson to fetch wait for.
  Future<void>? get _pendingSync => _usesKept ? null : _postLessonSyncInFlight;

  /// What the start of a [cardMode] lesson waits for: nothing when it is on the device.
  Future<void>? _syncBeforeStart(String cardMode) =>
      _controller.keptCards(cardMode) > 0 ? null : _pendingSync;
  Future<void>? _unknownFiltersRetry;
  bool _isInitializingController = false;
  bool _hasPerformedInitialLoad = false;
  bool _hasSignalledSplashReady = false;
  bool _isLanguageSwitchInProgress = false;

  /// True during language-switch load (topics/scripts/prefs + Leitner); hub progress and lesson
  /// scenario buttons stay gated until this clears. Workout prefetch runs afterward without holding this.
  bool _learnHubLessonActionsPending = false;
  final UserLanguageSwitchCoordinator _languageSwitchCoordinator =
      UserLanguageSwitchCoordinator();
  LearnStartSnapshot? _frozenLearnStartSnapshot;
  String? _frozenErrorMessage;
  bool? _frozenShowReportCard;
  bool? _frozenIsLessonActive;
  bool? _frozenIsLoggedOut;
  LearnStartSnapshot? _lessonStartSnapshotOverride;

  // Track previous user/languages to detect when learning language is changed in settings
  int? _previousUserId;
  String? _previousLangNative;
  String? _previousLangLearning;
  Timer? _searchLeitnerDebounceTimer;
  Timer? _dueCountRefreshTimer;
  int _lastHandledSingleConceptLessonKey = -1;
  bool _isStartingSingleConceptLesson = false;
  Future<void>? _postLessonSyncInFlight;
  late final _leitnerLoads = LatestLoadRunner(_loadLeitnerDistributionBody);

  /// Before [LearnController.filtersReady] a bins load would ask for the wrong
  /// cards (no topics: only cards without a topic), so it waits and runs once
  /// they are ([_prepareLearnFiltersBeforeWorkoutLoad]).
  bool _leitnerWaitsForFilters = false;
  List<Map<String, dynamic>> _learningScriptOptions = [];

  late final ConceptFilterSheetPrefsStore _learnFilterSheetPrefsStore =
      ConceptFilterSheetPrefsStore.forScope(ConceptFilterSheetPrefsScope.learn, kind: widget.kind);
  final ScrollController _hubScrollController = ScrollController();

  /// `"$userId|$learningLanguageCode"` after local topic prefs were applied for this session.
  String? _topicFilterPrefsAppliedKey;

  /// The deck ids of the last topics load: a deck new since (just followed,
  /// created or shared) is turned on in the filter.
  Set<int>? _knownTopicIds;

  // Torn off once: every tear-off of an extension method is a new closure, so removeListener
  // found none of them and a disposed screen's listener read its context (null check crash).
  late final VoidCallback _onAuthInitializedListener = _onAuthInitialized;
  late final List<(Listenable, VoidCallback)> _listeners = [
    (_controller, _onControllerChanged),
    (_topicsProviderRef, _onTopicsChanged),
    (_languagesProviderRef, _onLanguagesChanged),
    (_authProviderRef, _onAuthChanged),
    (_userCardsDataRefreshNotifier, _onUserCardsDataRefresh),
    (_connectivityProviderRef, _onConnectivityChanged),
    // Defer _loadTopics, _initializeController until tab is first shown (see build()).
    if (_authProviderRef.isInitializing)
      (_authProviderRef, _onAuthInitializedListener),
  ];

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
    _authProviderRef = authProvider;
    _topicsProviderRef = topicsProvider;
    _languagesProviderRef = languagesProvider;
    _connectivityProviderRef = Provider.of<ConnectivityProvider>(context, listen: false);
    _wasOnline = _connectivityProviderRef.isOnline;
    _controller = LearnController(
      authProvider,
      kind: widget.kind,
      lessonCompletionNotifier: lessonCompletionNotifier,
    );
    _userCardsDataRefreshNotifier =
        Provider.of<UserCardsDataRefreshNotifier>(context, listen: false);
    for (final (notifier, listener) in _listeners) {
      notifier.addListener(listener);
    }

    final user = authProvider.currentUser;
    _previousUserId = user?.id;
    _previousLangNative = user?.langNative;
    _previousLangLearning = user?.langLearning;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final (notifier, listener) in _listeners) {
      notifier.removeListener(listener);
    }
    _searchLeitnerDebounceTimer?.cancel();
    _dueCountRefreshTimer?.cancel();
    _controller.dispose();
    _hubScrollController.dispose();
    super.dispose();
  }

  /// Returns the Learn hub list to the top; no-op during a lesson or report.
  void scrollToTop() {
    if (!_hubScrollController.hasClients) return;
    _hubScrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void didUpdateWidget(covariant LearnScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCurrentTab && !oldWidget.isCurrentTab) {
      _refreshDueCountsOnForeground(fullRefresh: false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    // Lessons the API does not have yet go first: the counts then include them.
    unawaited(_controller.sendSavedLessons(
        () => _refreshDueCountsOnForeground(fullRefresh: widget.isCurrentTab)));
  }

  /// Loads the due counts again, when the hub shows.
  void refreshDueCounts() {
    if (widget.isCurrentTab) _refreshDueCountsOnForeground(fullRefresh: false);
  }

  void _refreshDueCountsOnForeground({required bool fullRefresh}) {
    if (!mounted || !_canRefreshHub) return;
    // Rebuild immediately so "in Xm" / due titles reflect the current time
    // even before the network round-trip completes.
    _mutateState(() {});
    if (fullRefresh) {
      unawaited(_handleRefresh());
    } else {
      unawaited(_refreshDueCounts());
    }
  }

  /// Used by [learn_screen_leitner_extension] (extensions cannot call [setState]).
  void _mutateState(VoidCallback fn) => setState(fn);

  int _graduationBinThreshold() => _leitnerDistribution?.graduationBin ?? 8;

  Color _leitnerBinColor(int bin) {
    return LeitnerBinChrome.fillForBin(
      bin,
      graduationBin: _graduationBinThreshold(),
    );
  }

  void _openLeitnerBinDrawer(LeitnerBinData binData) {
    final currentUser = _controller.currentUser;
    if (currentUser == null) return;
    final l10n = AppLocalizations.of(context)!;
    final reviewTimeLabel = leitnerBinReviewLabel(
      context,
      binData.bin,
      _leitnerDistribution?.settings ?? const LeitnerSettings(),
    );
    final drawerTitle = leitnerBinTitle(l10n, binData.bin);
    showDictionaryCardsDrawer(
      context: context,
      currentUser: currentUser,
      title: drawerTitle,
      totalItemsLabel: binData.count,
      titleDotColor: _leitnerBinColor(binData.bin),
      subtitle: reviewTimeLabel,
      dictionaryUserId: currentUser.id,
      topicIds: _controller.getEffectiveTopicIds(),
      includeWithoutTopic: _controller.showLemmasWithoutTopic,
      leitnerBins: '${binData.bin}',
      cardKinds: _controller.getEffectiveCardKinds(),
      wordTypes: _controller.getEffectiveWordTypes(),
      search: _controller.searchQuery.trim().isEmpty
          ? null
          : _controller.searchQuery.trim(),
      hasImages: _controller.getEffectiveHasImages(),
      hasAudio: _controller.getEffectiveHasAudio(),
      isComplete: _controller.getEffectiveIsComplete(),
      canEditCards: false,
      emptyTitle: l10n.learnBinDrawerEmptyTitle,
      emptyHint: l10n.learnBinDrawerEmptyHint,
      grid: true,
    );
  }

  void _showDismissConfirmation() async {
    final hasProgress = _controller.hasLessonAnswers;

    if (!hasProgress) {
      // No progress to save — the lesson stays in its pack.
      await _controller.dismissLesson();
      if (_lessonStartSnapshotOverride != null && mounted) {
        _mutateState(() => _lessonStartSnapshotOverride = null);
      }
      return;
    }

    final result = await showLeaveLessonDialog(context);

    if (result != null) {
      if (result == true) {
        // Save progress
        await _controller.dismissLesson(saveProgress: true);
        await _refreshAfterLessonSync();
      } else {
        // Discard progress — nothing is fetched: its cards come back with a later top-up.
        await _controller.dismissLesson(saveProgress: false);
        if (_lessonStartSnapshotOverride != null && mounted) {
          _mutateState(() => _lessonStartSnapshotOverride = null);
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
    if ((widget.isCurrentTab || widget.forceInitialLoad) &&
        !_hasPerformedInitialLoad) {
      _hasPerformedInitialLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        final authProvider = Provider.of<AuthProvider>(context, listen: false);
        await _prepareLearnFiltersBeforeWorkoutLoad(topicsProvider);
        if (!mounted) return;
        if (!authProvider.isInitializing) {
          _initializeController();
        }
      });
    }
    if (widget.isCurrentTab && _controller.currentUser != null) {
      _maybeSignalInitialPageReady();
      StartupTrace.mark('learn_shell_visible');
    }
    // When user opens Learn tab with no Leitner data (e.g. after login on Profile), start load so chart shows
    if (widget.isCurrentTab &&
        _controller.currentUser != null &&
        _controller.learningLanguage != null &&
        _controller.learningLanguage!.isNotEmpty &&
        _leitnerDistribution == null &&
        !_isLoadingLeitner &&
        !_leitnerIsKept) {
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
          final lessonActionsLocked = _learnHubLessonActionsPending || !_filtersSettled;
          final effectiveIsLoggedOut =
              freezeUi ? (_frozenIsLoggedOut ?? isLoggedOut) : isLoggedOut;
          // Without a connection the hub says so itself, and its kept lessons still start.
          final hideLoadError = !isOnline && !_controller.hasNoLearningLanguageError;
          final effectiveErrorMessage = freezeUi
              ? _frozenErrorMessage
              : hideLoadError
                  ? null
                  : _controller.errorMessage;
          final effectiveShowReportCard = freezeUi
              ? (_frozenShowReportCard ?? false)
              : _controller.showReportCard;
          final effectiveIsLessonActive = freezeUi
              ? (_frozenIsLessonActive ?? false)
              : _controller.isLessonActive;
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
          // Keep start content mounted even while lesson/report/error is shown,
          // so the hub does not reset after closing a lesson.
          LeitnerDistribution? displayLeitnerDistribution;
          if (effectiveIsLoggedOut) {
            // Dummy data: New 20, bins 1-7 learning and bin 8 graduated.
            const dummyBinCounts1to7 = [5, 4, 3, 2, 3, 3, 4];
            final dummyBins = <LeitnerBinData>[
              for (int i = 0; i < dummyBinCounts1to7.length; i++)
                LeitnerBinData(
                  bin: i + 1,
                  count: dummyBinCounts1to7[i],
                  countDue: 0,
                  countNotDue: dummyBinCounts1to7[i],
                ),
              LeitnerBinData(
                bin: 8,
                count: 25,
                countDue: 0,
                countNotDue: 25,
              ), // graduated
            ];
            displayLeitnerDistribution = LeitnerDistribution(
              languageCode: '',
              distribution: dummyBins,
              newConceptsCount: 20,
              graduationBin: 8,
            );
          } else {
            displayLeitnerDistribution =
                frozenStart?.leitnerDistribution ?? _leitnerDistribution;
          }

          final learnHub = LessonStartWidget(
            kind: widget.kind,
            header: widget.hubHeader,
            tutorialRunId: widget.tutorialRunId,
            cardCount: effectiveStartSnapshot?.cardCount ??
                _controller.concepts.length,
            totalConceptsCount: effectiveStartSnapshot?.totalConceptsCount ??
                _controller.totalConceptsCount,
            filteredConceptsCount:
                effectiveStartSnapshot?.filteredConceptsCount ??
                    _controller.filteredConceptsCount,
            conceptsWithBothLanguagesCount: effectiveIsLoggedOut
                ? 85
                : (effectiveStartSnapshot?.conceptsWithBothLanguagesCount ??
                    _controller.conceptsWithBothLanguagesCount),
            conceptsWithoutCardsCount:
                effectiveStartSnapshot?.conceptsWithoutCardsCount ??
                    _controller.conceptsWithoutCardsCount,
            dueCardsCount: effectiveStartSnapshot?.dueCardsCount ??
                _controller.dueCardsCount,
            cardsToLearn: effectiveStartSnapshot?.cardsToLearn ??
                _controller.cardsToLearn,
            cardMode: effectiveStartSnapshot?.cardMode ?? _controller.cardMode,
            onFilterPressed: !effectiveIsLoggedOut && !freezeUi
                ? () => unawaited(_showLearnFilterSheet())
                : null,
            // The topic decks aside: a search.
            filterActive: _controller.searchQuery.trim().isNotEmpty,
            onLeitnerBinTap: !effectiveIsLoggedOut && !freezeUi
                ? _openLeitnerBinDrawer
                : null,
            onGenerateAndStartLesson:
                effectiveIsLoggedOut || lessonActionsLocked
                    ? null
                    : (cardMode) async {
                        await _syncBeforeStart(cardMode);
                        if (mounted) {
                          setState(() {
                            _lessonStartSnapshotOverride ??=
                                LearnStartSnapshot.fromState(
                              controller: _controller,
                              leitnerDistribution: _leitnerDistribution,
                              isLoadingLeitner: _isLoadingLeitner,
                            );
                          });
                        }
                        // Only the lesson asked for: without it, another
                        // one may still be on the hub.
                        final started =
                            await _controller.generateWorkout(cardMode) &&
                                _controller.startLesson();
                        if (!started && mounted) {
                          setState(() {
                            _lessonStartSnapshotOverride = null;
                          });
                        }
                      },
            isLessonReady: effectiveIsLoggedOut || lessonActionsLocked
                ? null
                : (scenario) {
                    final cardMode = LessonScenarioRegistry.configFor(scenario).startCardMode;
                    return _syncBeforeStart(cardMode) == null &&
                        _controller.canStartLessonFromCurrentWorkout(cardMode);
                  },
            sessionStatsRefreshing: !effectiveIsLoggedOut &&
                !freezeUi &&
                _pendingSync != null,
            leitnerDistribution: displayLeitnerDistribution,
            userId: _controller.currentUser?.id,
            onNavigateToProfile: widget.onNavigateToProfile,
            onRefreshLeitner:
                effectiveIsLoggedOut ? null : () => _loadLeitnerDistribution(),
            isLoadingLeitner: effectiveIsLoggedOut
                ? false
                : (frozenStart?.isLoadingLeitner ?? _isLoadingLeitner),
            intervalStartHours:
                _controller.currentUser?.leitnerIntervalStart ?? 23,
            isOnline: isOnline,
            usesKept: _usesKept,
            keptCards: effectiveIsLoggedOut ? null : _controller.keptCards,
            keptDueCards: effectiveIsLoggedOut ? null : _controller.keptDueCards,
          );

          final startCardsTab = AppRefreshIndicator(
            onRefresh: _pullToRefresh,
            child: LearnHubScrollView(
              controller: _hubScrollController,
              child: learnHub,
            ),
          );

          final showStartCardsTab = effectiveErrorMessage == null &&
              !effectiveShowReportCard &&
              !effectiveIsLessonActive;
          if (widget.isCurrentTab &&
              showStartCardsTab &&
              !_controller.isLoading &&
              !_controller.isRefreshing) {
            StartupTrace.mark('learn_first_interactive');
          }

          Widget? nonStartCardsTab;
          if (effectiveErrorMessage != null && !effectiveIsLoggedOut) {
            nonStartCardsTab = AppRefreshIndicator(
              onRefresh: _pullToRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (widget.hubHeader != null) widget.hubHeader!,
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
            nonStartCardsTab = LessonReportCardWidget(
              performances: _controller.exercisePerformances,
              exercises: _controller.exercises,
              nativeLanguageCode: _controller.nativeLanguage,
              learningLanguageCode: _controller.learningLanguage,
              kind: widget.kind,
              onDone: _handleReportCardDone,
            );
          } else if (effectiveIsLessonActive) {
            nonStartCardsTab = LearnLessonView(
              controller: _controller,
              onFinish: _handleFinishLesson,
              onDismiss: _showDismissConfirmation,
            );
          }

          final cardsTab = Stack(
            fit: StackFit.expand,
            children: [
              startCardsTab,
              if (nonStartCardsTab != null)
                overlayDismissScope(
                  enabled: true,
                  onDismiss: effectiveShowReportCard
                      ? _handleReportCardDone
                      : _showDismissConfirmation,
                  child: Material(
                    color: Theme.of(context).colorScheme.surface,
                    child: nonStartCardsTab,
                  ),
                ),
            ],
          );

          return Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!widget.omitScreenHeader)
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
