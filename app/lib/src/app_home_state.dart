part of 'app_home.dart';

class _TalivoAppHomeState extends State<TalivoAppHome> {
  final List<int> _navPulseTicks = List<int>.filled(AppHomeTabIndex.count, 0);
  int _currentIndex = AppHomeTabIndex.learn;
  SingleConceptLessonRequest? _pendingSingleConceptLesson;
  int _pendingSingleConceptLessonKey = 0;
  bool _initialTabScheduled = false;
  bool _didRefreshNotificationsOnColdStart = false;
  bool _didSetSplashReadyForLoggedOut = false;
  bool _didSetSplashReadyForLoggedIn = false;
  bool _didSetSplashReadyForLanguageGate = false;
  bool _wasNeedsLanguageSetup = false;
  bool _languageGateIsFirstSetup = false;
  /// One per bottom-bar item: the tabs, then the language ([AppHomeBottomNav.languageItem], first in the bar).
  final List<GlobalKey> _tourTabKeys =
      List<GlobalKey>.generate(AppHomeBottomNav.itemCount, (_) => GlobalKey());
  OverlayEntry? _tourOverlayEntry;
  int _tourStep = 0;
  int? _previousUserIdForLogout;
  (int, int)? _previousUserKeyForStartup;
  bool _forceInitialProfileLoad = false;
  bool _forceInitialLearnLoad = false;
  _StartupPreloadPhase _startupPreloadPhase = _StartupPreloadPhase.idle;
  final List<Timer> _startupLoadTimers = <Timer>[];
  StreamSubscription<PushData>? _foregroundPushSub;
  StreamSubscription<PushData>? _openedPushSub;
  final GlobalKey _languageFlagKey = GlobalKey();
  final GlobalKey<ScaffoldState> _wideScreenScaffoldKey =
      GlobalKey<ScaffoldState>();
  final GlobalKey<ScaffoldState> _smallScreenScaffoldKey =
      GlobalKey<ScaffoldState>();
  final GlobalKey<CardsScreenState> _cardsScreenKey =
      GlobalKey<CardsScreenState>();
  final GlobalKey<LearnTabScreenState> _learnScreenKey =
      GlobalKey<LearnTabScreenState>();
  final GlobalKey<CardsScreenState> _phrasesCardsScreenKey =
      GlobalKey<CardsScreenState>();
  final GlobalKey<LearnTabScreenState> _phrasesLearnScreenKey =
      GlobalKey<LearnTabScreenState>();
  final GlobalKey<CourseScreenState> _courseScreenKey =
      GlobalKey<CourseScreenState>();
  final GlobalKey<TheoryCardsScreenState> _theoryCardsScreenKey =
      GlobalKey<TheoryCardsScreenState>();
  final GlobalKey<SymbolsScreenState> _symbolsScreenKey =
      GlobalKey<SymbolsScreenState>();
  final GlobalKey<SymbolCardsScreenState> _symbolCardsScreenKey =
      GlobalKey<SymbolCardsScreenState>();
  final GlobalKey<ProfileScreenState> _profileScreenKey =
      GlobalKey<ProfileScreenState>();

  final ScrollController _infoDrawerScrollController = ScrollController();

  /// Persisted while the shell lives — drawer subtrees are disposed when closed.
  double _infoDrawerScrollOffset = 0;
  final Set<String> _infoDrawerExpandedSectionKeys = <String>{};
  final ScaffoldDrawerDragLockController _drawerDragLock =
      ScaffoldDrawerDragLockController();

  void _mutateHomeState(VoidCallback fn) => setState(fn);

  void _persistInfoScrollOffset() {
    final c = _infoDrawerScrollController;
    if (c.hasClients) {
      _infoDrawerScrollOffset = c.offset;
    }
  }

  void _clampJumpScroll(ScrollController c, double offset) {
    if (!c.hasClients) return;
    final max = c.position.maxScrollExtent;
    c.jumpTo(offset.clamp(0.0, max));
  }

  void _restoreInfoDrawerScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _clampJumpScroll(_infoDrawerScrollController, _infoDrawerScrollOffset);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _clampJumpScroll(_infoDrawerScrollController, _infoDrawerScrollOffset);
      });
    });
  }

  void _onStartDrawerChanged(bool isOpened) {
    if (isOpened) {
      _restoreInfoDrawerScroll();
    }
  }

  @override
  void initState() {
    super.initState();
    _registerSessionExpiredHandler();
    _setupPushNotificationOpenHandling();
    _setupForegroundNotificationRefresh();
    SingleConceptLessonNotifier().addListener(_onSingleConceptLessonRequested);
    _infoDrawerScrollController.addListener(_persistInfoScrollOffset);
    _drawerDragLock.addListener(_onDrawerDragLockChanged);
  }

  void _onDrawerDragLockChanged() {
    if (mounted) setState(() {});
  }

  /// The tabs, with the side edges switching the mode where the bar shows its switch, unless
  /// something open over a tab owns the edges ([_drawerDragLock]).
  Widget _modeEdgeSwipe(BuildContext context, Widget tabs) {
    final studyMode = context.watch<StudyModeProvider>();
    return StudyModeEdgeSwipe(
      enabled: _drawerDragLock.dragEnabled && AppHomeBarTitle.showsSwitch(_currentIndex, studyMode),
      mode: studyMode.mode,
      modes: studyMode.modes,
      onChanged: studyMode.select,
      child: tabs,
    );
  }

  @override
  void dispose() {
    _removeAppTourOverlay();
    _drawerDragLock.removeListener(_onDrawerDragLockChanged);
    _drawerDragLock.dispose();
    SingleConceptLessonNotifier()
        .removeListener(_onSingleConceptLessonRequested);
    _infoDrawerScrollController.removeListener(_persistInfoScrollOffset);
    _infoDrawerScrollController.dispose();
    _foregroundPushSub?.cancel();
    _openedPushSub?.cancel();
    for (final timer in _startupLoadTimers) {
      timer.cancel();
    }
    _startupLoadTimers.clear();
    super.dispose();
  }

  /// The bell, without a connection the offline symbol; on the wide shell (no bottom bar) also the mode switch and the language flag.
  List<Widget> _homeAppBarActions(BuildContext context, {required bool wide}) {
    final icon = context.watch<ConnectivityProvider>().isOnline
        ? NotificationBell(onTapItem: (type, payload) => _onNotificationTap(type, payload, context))
        : const OfflineSymbol();
    // On Apple's glass (iOS 26) bar buttons sit in a glass bubble.
    final bell = Padding(
      padding: const EdgeInsets.only(right: 8),
      child: AppleGlass.isUsed ? TopBarBubble(child: icon) : icon,
    );
    if (!wide) return [bell];
    final studyMode = context.watch<StudyModeProvider>();
    return [
      if (AppHomeBarTitle.showsSwitch(_currentIndex, studyMode))
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Center(
            child: StudyModeSwitch(mode: studyMode.mode, modes: studyMode.modes, onChanged: studyMode.select),
          ),
        ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 8),
        child: LearningLanguageAppBarMenu(),
      ),
      bell,
    ];
  }

  /// The bottom bar's language item: the learning-language picker, opening from it.
  void _onLanguageNavTap() =>
      unawaited(showLearningLanguagePicker(context, anchor: _languageFlagRect()));

  /// The bottom bar flag's rect on screen, null while it is not laid out.
  Rect? _languageFlagRect() {
    final box = _languageFlagKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Opens [tab] in [mode] (a notification, the theory cards' empty note).
  void _openTab(int tab, {StudyMode? mode}) {
    if (mode != null) unawaited(context.read<StudyModeProvider>().select(mode));
    if (!mounted || _currentIndex == tab) return;
    setState(() => _currentIndex = tab);
  }

  /// A "cards due" notification was tapped: a Learn hub that shows already counts again; one that
  /// is opened by it does so by itself.
  void _refreshDueCounts() {
    _learnScreenKey.currentState?.refreshDueCounts();
    _phrasesLearnScreenKey.currentState?.refreshDueCounts();
  }

  void _onSingleConceptLessonRequested() {
    final request = SingleConceptLessonNotifier().requested;
    if (request == null || !mounted) return;
    _dismissShellOverlaysForSingleConceptLesson();
    // Learn in the mode of the card's kind: Words or Phrases.
    unawaited(context.read<StudyModeProvider>().select(request.kind.mode));
    setState(() {
      _pendingSingleConceptLesson = request;
      _pendingSingleConceptLessonKey++;
      _currentIndex = AppHomeTabIndex.learn;
    });
    SingleConceptLessonNotifier().clear();
  }

  /// The card the Learn screen of [kind] is to give a lesson for, if any.
  int? _singleConceptLessonFor(CardKind kind) {
    final request = _pendingSingleConceptLesson;
    return request != null && request.kind == kind ? request.conceptId : null;
  }

  void _dismissShellOverlaysForSingleConceptLesson() {
    if (!mounted) return;
    _wideScreenScaffoldKey.currentState?.closeDrawer();
    _smallScreenScaffoldKey.currentState?.closeDrawer();
  }

  void _consumeSingleConceptLessonRequest() {
    if (!mounted) return;
    setState(() {
      _pendingSingleConceptLesson = null;
    });
  }

  void _registerSessionExpiredHandler() {
    DateTime? lastSessionExpiredSnackAt;
    // Not called just after the session ended on purpose (sign-out, account deletion).
    appSession.onExpired = () {
      // Defer: 401 during another widget's build would call setState during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = context;
        Provider.of<AuthProvider>(ctx, listen: false).logout();
        setState(() => _currentIndex = AppHomeTabIndex.profile);
        final now = DateTime.now();
        if (lastSessionExpiredSnackAt != null &&
            now.difference(lastSessionExpiredSnackAt!) <
                const Duration(seconds: 2)) {
          return;
        }
        lastSessionExpiredSnackAt = now;
        final message = AppLocalizations.of(ctx)?.authSessionExpired ??
            'Session expired. Please log in again.';
        ScaffoldMessenger.of(ctx)
            .showSnackBar(SnackBar(content: Text(message)));
      });
    };
  }

  void _goToProfileTab() {
    setState(() => _currentIndex = AppHomeTabIndex.profile);
  }

  void _startStartupLoadingCycle() {
    if (!mounted) return;
    _clearStartupPreloadTimers();
    // Only the visible tab (Learn) loads now. The others wait
    // until the user opens them, so app-open does not stampede the API.
    _setStartupPreloadPhase(_StartupPreloadPhase.initial);
  }

  void _setStartupPreloadPhase(_StartupPreloadPhase phase) {
    if (!mounted) return;
    if (_startupPreloadPhase == phase) return;
    setState(() {
      _startupPreloadPhase = phase;
      switch (phase) {
        case _StartupPreloadPhase.idle:
          _forceInitialProfileLoad = false;
          _forceInitialLearnLoad = false;
          break;
        case _StartupPreloadPhase.initial:
        case _StartupPreloadPhase.stage1:
        case _StartupPreloadPhase.stage2:
          _forceInitialProfileLoad = false;
          _forceInitialLearnLoad = true;
          // A session opens on Learn, after a sign-in too. Only a new
          // account's language step ends on Cards (where its tour starts).
          _currentIndex = AppHomeTabIndex.learn;
          break;
      }
    });
  }

  void _markShellReadyTrace() {
    StartupTrace.mark('home_shell_visible');
  }

  void _markSplashDismissedTrace(SplashHoldProvider splashHold) {
    if (splashHold.isInitialPageReady) {
      StartupTrace.mark('flutter_splash_dismissed');
    }
  }

  void _markInitialTabInteractiveTrace() {
    if (_currentIndex == AppHomeTabIndex.cards) {
      StartupTrace.mark('cards_tab_selected');
    } else if (_currentIndex == AppHomeTabIndex.learn) {
      StartupTrace.mark('learn_tab_selected');
    } else if (_currentIndex == AppHomeTabIndex.profile) {
      StartupTrace.mark('profile_tab_selected');
    }
  }

  void _clearStartupPreloadTimers() {
    for (final timer in _startupLoadTimers) {
      timer.cancel();
    }
    _startupLoadTimers.clear();
  }

  /// Cards and Learn show their symbols, words, phrases or theory screen ([StudyModeTabSlot]).
  List<Widget> _buildScreens(void Function() onNavigateToProfile,
      int currentIndex, StudyModeProvider studyMode) {
    final mode = studyMode.mode;
    final ready = studyMode.ready;
    bool shown(int tab, StudyMode inMode) =>
        ready && currentIndex == tab && mode == inMode;
    // Words and Phrases: the same two screens, each of its own kind of cards.
    Widget cards(CardKind kind, GlobalKey<CardsScreenState> key) => CardsScreen(
          key: key,
          kind: kind,
          isCurrentTab: shown(AppHomeTabIndex.cards, kind.mode),
          onNavigateToProfile: onNavigateToProfile,
        );
    Widget learn(CardKind kind, GlobalKey<LearnTabScreenState> key) => LearnTabScreen(
          key: key,
          kind: kind,
          isCurrentTab: shown(AppHomeTabIndex.learn, kind.mode),
          forceInitialLoad: _forceInitialLearnLoad,
          onNavigateToProfile: onNavigateToProfile,
          singleConceptLessonRequestId: _singleConceptLessonFor(kind),
          singleConceptLessonRequestKey: _pendingSingleConceptLessonKey,
          onSingleConceptLessonRequestConsumed:
              _consumeSingleConceptLessonRequest,
        );
    return [
      StudyModeTabSlot(
        mode: mode,
        ready: ready,
        symbols: (_) => SymbolCardsScreen(
          key: _symbolCardsScreenKey,
          isCurrentTab: shown(AppHomeTabIndex.cards, StudyMode.symbols),
        ),
        vocabulary: (_) => cards(CardKind.words, _cardsScreenKey),
        phrases: (_) => cards(CardKind.sentences, _phrasesCardsScreenKey),
        theory: (_) => TheoryCardsScreen(
          key: _theoryCardsScreenKey,
          isCurrentTab: shown(AppHomeTabIndex.cards, StudyMode.theory),
          onOpenLearn: () => _openTab(AppHomeTabIndex.learn),
        ),
      ),
      StudyModeTabSlot(
        mode: mode,
        ready: ready,
        symbols: (_) => SymbolsScreen(
          key: _symbolsScreenKey,
          isCurrentTab: shown(AppHomeTabIndex.learn, StudyMode.symbols),
        ),
        vocabulary: (_) => learn(CardKind.words, _learnScreenKey),
        phrases: (_) => learn(CardKind.sentences, _phrasesLearnScreenKey),
        theory: (_) => CourseScreen(
          key: _courseScreenKey,
          isCurrentTab: shown(AppHomeTabIndex.learn, StudyMode.theory),
        ),
      ),
      ProfileScreen(
        key: _profileScreenKey,
        isCurrentTab: currentIndex == AppHomeTabIndex.profile,
        forceInitialLoad: _forceInitialProfileLoad,
      ),
    ];
  }

  void _onNotificationTap(HeavyTaskType type, Map<String, dynamic>? payload,
      BuildContext scaffoldContext) {
    if (type == HeavyTaskType.cardsDue) {
      final target = appHomePushTarget('cards_due', payload)!;
      _openTab(target.tab, mode: target.mode);
      _refreshDueCounts();
      return;
    }
    if (type == HeavyTaskType.trophyAwarded) {
      final trophyId = payload?['trophyId'] as int?;
      if (trophyId != null && scaffoldContext.mounted) {
        _openTrophyDrawerForNotification(scaffoldContext, trophyId);
      }
      return;
    }
    if (type == HeavyTaskType.topicShare) {
      final topicId = payload?['topicId'] as int?;
      if (topicId != null && scaffoldContext.mounted) {
        _openTopicDrawerFromNotification(
          scaffoldContext,
          topicId,
          topicName: payload?['topicName'] as String?,
          actorUserId: payload?['actorUserId'] as int?,
          actorUsername: payload?['actorUsername'] as String?,
        );
      }
      return;
    }
    if (type == HeavyTaskType.flashcardExport) {
      // The exports sheet: the PDF opens from there, a failed one is tried again there.
      if (scaffoldContext.mounted) showFlashcardExportsSheet(scaffoldContext);
      return;
    }
    if (type == HeavyTaskType.friendRequest) {
      final actorUserId = payload?['actorUserId'] as int?;
      final showActions = payload?['showActions'] as bool? ?? false;
      if (actorUserId != null && scaffoldContext.mounted) {
        _openFriendRequestDrawerFromNotification(
          scaffoldContext,
          actorUserId,
          showActions: showActions,
        );
      }
      return;
    }
    // Switch to Cards for generateLemmas
    setState(() {
      _currentIndex = AppHomeTabIndex.cards;
    });
  }

  /// Fetches current user's trophies, finds the group containing [trophyId], and opens the trophy detail drawer.
  Future<void> _openTrophyDrawerForNotification(
      BuildContext context, int trophyId) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    if (user == null || !context.mounted) return;
    try {
      final trophies = await TrophyService.getMyTrophies();
      if (!context.mounted) return;
      final group = _findTrophyGroupContaining(trophies, trophyId);
      if (group != null && group.isNotEmpty && context.mounted) {
        showTrophyDetailDrawer(
          context,
          group: group,
          owner: user,
        );
      }
    } catch (_) {
      if (context.mounted) {
        AppSnackbar.showError(context, 'Could not load trophy');
      }
    }
  }

  Future<void> _openTopicDrawerFromNotification(
    BuildContext context,
    int topicId, {
    String? topicName,
    int? actorUserId,
    String? actorUsername,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    if (user == null || !context.mounted) return;
    Topic? topic = await TopicService.getTopicForNotification(topicId);
    topic ??= _buildPendingTopicFromNotification(
      user: user,
      topicId: topicId,
      topicName: topicName,
      actorUserId: actorUserId,
      actorUsername: actorUsername,
    );
    if (!context.mounted) return;
    if (topic == null) {
      AppSnackbar.showError(context, 'Could not load topic');
      return;
    }
    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: user,
    );
  }

  Topic? _buildPendingTopicFromNotification({
    required User user,
    required int topicId,
    String? topicName,
    int? actorUserId,
    String? actorUsername,
  }) {
    final resolvedName = (topicName ?? '').trim();
    if (resolvedName.isEmpty) return null;
    return Topic(
      id: topicId,
      name: resolvedName,
      createdByUserId: actorUserId ?? 0,
      createdByUsername:
          (actorUsername ?? '').trim().isEmpty ? null : actorUsername!.trim(),
      visibility: 'private',
      userShared: true,
      userShareStatus: 'pending',
      userTopicOwner: false,
    );
  }

  Future<void> _openFriendRequestDrawerFromNotification(
    BuildContext context,
    int actorUserId, {
    required bool showActions,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = auth.currentUser;
    if (currentUser == null || !context.mounted) return;
    final actorUser = await UserService.getUserById(actorUserId);
    if (!context.mounted) return;
    if (actorUser == null) {
      AppSnackbar.showError(context, 'Could not load user');
      return;
    }
    showUserProfileDrawer(
      context: context,
      viewedUser: actorUser,
      currentUser: currentUser,
      showFriendRequestActions: showActions,
    );
  }

  /// The group (as TrophiesContent groups them: [Trophy.groupKey]) that contains trophy [id].
  static List<Trophy>? _findTrophyGroupContaining(
      List<Trophy> trophies, int id) {
    for (final group in Trophy.grouped(trophies)) {
      if (group.any((t) => t.id == id)) return group;
    }
    return null;
  }

  void _onBottomNavTap(int tappedIndex) {
    final index = AppHomeTabIndex.clamp(tappedIndex);
    if (index == _currentIndex) {
      final mode = context.read<StudyModeProvider>().mode;
      if (index == AppHomeTabIndex.cards) {
        switch (mode) {
          case StudyMode.symbols:
            _symbolCardsScreenKey.currentState?.scrollToTop();
          case StudyMode.vocabulary:
            _cardsScreenKey.currentState?.scrollToTop();
          case StudyMode.phrases:
            _phrasesCardsScreenKey.currentState?.scrollToTop();
          case StudyMode.theory:
            _theoryCardsScreenKey.currentState?.scrollToTop();
        }
      } else if (index == AppHomeTabIndex.learn) {
        switch (mode) {
          case StudyMode.symbols:
            _symbolsScreenKey.currentState?.scrollToTop();
          case StudyMode.vocabulary:
            _learnScreenKey.currentState?.scrollToTop();
          case StudyMode.phrases:
            _phrasesLearnScreenKey.currentState?.scrollToTop();
          case StudyMode.theory:
            _courseScreenKey.currentState?.scrollToTop();
        }
      } else if (index == AppHomeTabIndex.profile) {
        _profileScreenKey.currentState?.scrollToTop();
      }
      return;
    }
    setState(() {
      _currentIndex = index;
      _navPulseTicks[index]++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer3<AuthProvider, SplashHoldProvider, LanguagesProvider>(
      builder: (context, auth, splashHold, languagesProvider, _) {
        _markShellReadyTrace();
        _markSplashDismissedTrace(splashHold);
        _markInitialTabInteractiveTrace();
        _scheduleInitialTabIfNeeded(auth);
        _markSplashReadyWhenLoggedOut(auth);
        _markSplashReadyWhenLoggedIn(auth);
        _syncLoginLogoutTransitions(auth);
        _refreshNotificationsOnColdStartIfNeeded(auth);
        final l10n = AppLocalizations.of(context)!;
        _currentIndex = AppHomeTabIndex.clamp(_currentIndex);
        final needsLanguageSetup =
            _syncLanguageGateSplash(auth, languagesProvider);
        final List<String> screenTitles = [
          l10n.navCards,
          l10n.navLearn,
          l10n.navProfile,
        ];
        final currentTitle = screenTitles[_currentIndex];
        final screens = _buildScreens(_goToProfileTab, _currentIndex,
            context.watch<StudyModeProvider>());
        final learning = auth.currentUser?.langLearning;

        final bottomNav = AppHomeBottomNav(
          currentIndex: _currentIndex,
          navPulseTicks: _navPulseTicks,
          onTap: _onBottomNavTap,
          l10n: l10n,
          languageCode: learning,
          languageLabel: learningLanguageShortLabel(
              context, languagesProvider.languages, learning),
          languageTooltip: learningLanguageLabel(
              context, languagesProvider.languages, learning),
          onLanguageTap: _onLanguageNavTap,
          itemKeys: _tourTabKeys,
          languageFlagAnchor: _languageFlagKey,
          avatarId: auth.currentUser?.avatar,
          avatarSeed: auth.currentUser?.id,
        );
        final showActions = auth.isLoggedIn &&
            !auth.isInitializing &&
            auth.currentUser != null &&
            !auth.currentUser!.needsLanguageSetup;

        final content = ScaffoldDrawerDragLockScope(
          controller: _drawerDragLock,
          child: PopScope(
            canPop: false,
            child: Builder(
              builder: (context) {
                final screenWidth = MediaQuery.sizeOf(context).width;
                const breakpoint = 1024.0;
                final isWideScreen = screenWidth >= breakpoint;

                if (isWideScreen) {
                  const maxWidth = 1400.0;
                  return Scaffold(
                    key: _wideScreenScaffoldKey,
                    onDrawerChanged: _onStartDrawerChanged,
                    // The info drawer opens from the bar's logo only: the edges switch the mode.
                    drawerEnableOpenDragGesture: false,
                    appBar: TopAppBar(
                      title: currentTitle,
                      currentIndex: _currentIndex,
                      onNavigationChanged: _onBottomNavTap,
                      showNavigation: true,
                      onLogoPressed: () {
                        _wideScreenScaffoldKey.currentState?.openDrawer();
                      },
                      actions: showActions
                          ? _homeAppBarActions(context, wide: true)
                          : const [],
                    ),
                    drawer: InfoDrawer(
                      showTheory: context.watch<StudyModeProvider>().hasCourse,
                      scrollController: _infoDrawerScrollController,
                      expandedSectionKeys: _infoDrawerExpandedSectionKeys,
                      onExpandedSectionKeysChanged: (next) {
                        setState(() {
                          _infoDrawerExpandedSectionKeys
                            ..clear()
                            ..addAll(next);
                        });
                      },
                    ),
                    body: LayoutBuilder(
                      builder: (context, constraints) {
                        final availableWidth = constraints.maxWidth;
                        final contentWidth = availableWidth < maxWidth
                            ? availableWidth
                            : maxWidth;
                        return Center(
                          child: SizedBox(
                            width: contentWidth,
                            child: _modeEdgeSwipe(
                              context,
                              IndexedStack(
                                index: _currentIndex,
                                children: screens,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                } else {
                  return Scaffold(
                    key: _smallScreenScaffoldKey,
                    onDrawerChanged: _onStartDrawerChanged,
                    // The info drawer opens from the bar's logo only: the edges switch the mode.
                    drawerEnableOpenDragGesture: false,
                    appBar: TopAppBar(
                      title: currentTitle,
                      titleWidget: AppHomeBarTitle(tabIndex: _currentIndex),
                      showNavigation: false,
                      omitTitle: false,
                      onLogoPressed: () {
                        _smallScreenScaffoldKey.currentState?.openDrawer();
                      },
                      actions: showActions
                          ? _homeAppBarActions(context, wide: false)
                          : const [],
                    ),
                    drawer: InfoDrawer(
                      showTheory: context.watch<StudyModeProvider>().hasCourse,
                      scrollController: _infoDrawerScrollController,
                      expandedSectionKeys: _infoDrawerExpandedSectionKeys,
                      onExpandedSectionKeysChanged: (next) {
                        setState(() {
                          _infoDrawerExpandedSectionKeys
                            ..clear()
                            ..addAll(next);
                        });
                      },
                    ),
                    body: _modeEdgeSwipe(
                      context,
                      AppleGlass.isUsed
                          ? TopEdgeFade(child: IndexedStack(index: _currentIndex, children: screens))
                          : IndexedStack(index: _currentIndex, children: screens),
                    ),
                    // Apple's glass bar floats: the tabs scroll under it.
                    extendBody: AppHomeGlassTabBar.isUsed,
                    bottomNavigationBar: auth.isLoggedIn && !needsLanguageSetup
                        ? bottomNav
                        : null,
                  );
                }
              },
            ),
          ),
        );
        return Stack(
          children: [
            content,
            if (!splashHold.isInitialPageReady)
              const Positioned.fill(child: AppSplashScreen()),
            // Asks about cards that may belong to the other subject, once the home shows.
            if (splashHold.isInitialPageReady && !needsLanguageSetup)
              const KindSuggestionCoordinator(key: ValueKey('kind-suggestions')),
            // Covers the home at once on sign-in (the tabs behind it have no
            // language yet), and fades out once the languages are saved, over
            // Cards loading them.
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !needsLanguageSetup,
                child: AnimatedSwitcher(
                  duration: Duration.zero,
                  reverseDuration: const Duration(milliseconds: 350),
                  child: needsLanguageSetup
                      ? const Material(child: LanguageOnboardingScreen())
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
