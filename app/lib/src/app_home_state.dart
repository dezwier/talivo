part of 'app_home.dart';

class _TalivoAppHomeState extends State<TalivoAppHome> {
  final List<int> _navPulseTicks = List<int>.filled(4, 0);
  int _currentIndex = 0;
  int? _pendingSingleConceptLessonId;
  int _pendingSingleConceptLessonKey = 0;
  bool _initialTabScheduled = false;
  bool _didRefreshNotificationsOnColdStart = false;
  bool _didSetSplashReadyForLoggedOut = false;
  bool _didSetSplashReadyForLoggedIn = false;
  bool _didSetSplashReadyForLanguageGate = false;
  bool _wasNeedsLanguageSetup = false;
  int? _previousUserIdForLogout;
  int? _previousUserIdForStartup;
  bool _forceInitialProfileLoad = false;
  bool _forceInitialLearnLoad = false;
  bool _forceInitialCardsLoad = false;
  _StartupPreloadPhase _startupPreloadPhase = _StartupPreloadPhase.idle;
  bool _startupCycleColdRestart = false;
  bool _didRunColdRestartCycle = false;
  bool _wasAuthInitializing = true;
  final List<Timer> _startupLoadTimers = <Timer>[];
  StreamSubscription<RemoteMessage>? _foregroundPushSub;
  final GlobalKey<ScaffoldState> _wideScreenScaffoldKey =
      GlobalKey<ScaffoldState>();
  final GlobalKey<ScaffoldState> _smallScreenScaffoldKey =
      GlobalKey<ScaffoldState>();
  final GlobalKey<CardsScreenState> _cardsScreenKey =
      GlobalKey<CardsScreenState>();

  final ScrollController _infoDrawerScrollController = ScrollController();

  /// Persisted while the shell lives — drawer subtrees are disposed when closed.
  double _infoDrawerScrollOffset = 0;
  final Set<String> _infoDrawerExpandedSectionKeys = <String>{};

  /// `null` while checking the API; `false` when none or error; `true` when the catalog has entries.
  bool? _grammarCatalogHasFeatures;
  String? _grammarCatalogRequestedLearning;
  String? _grammarCatalogRequestedNative;
  int _grammarCatalogAvailabilitySeq = 0;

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
    _loadThemePreference();
    _registerSessionExpiredHandler();
    _setupPushNotificationOpenHandling();
    _setupForegroundNotificationRefresh();
    SingleConceptLessonNotifier().addListener(_onSingleConceptLessonRequested);
    _infoDrawerScrollController.addListener(_persistInfoScrollOffset);
  }

  @override
  void dispose() {
    SingleConceptLessonNotifier()
        .removeListener(_onSingleConceptLessonRequested);
    _infoDrawerScrollController.removeListener(_persistInfoScrollOffset);
    _infoDrawerScrollController.dispose();
    _foregroundPushSub?.cancel();
    for (final timer in _startupLoadTimers) {
      timer.cancel();
    }
    _startupLoadTimers.clear();
    super.dispose();
  }

  List<Widget> _homeAppBarActions(BuildContext context, AuthProvider auth) {
    const separatorColor = Colors.white;
    Widget actionSlot(
      Widget child, {
      double horizontal = 6,
    }) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontal),
        child: child,
      );
    }

    Widget separator() {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: VerticalDivider(
          width: 1,
          thickness: 1,
          color: separatorColor.withValues(alpha: 0.1),
        ),
      );
    }

    return [
      actionSlot(const LearningLanguageAppBarMenu(), horizontal: 8),
      separator(),
      actionSlot(
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: NotificationIconButton(
            onTapItem: (type, payload) =>
                _onNotificationTap(type, payload, context),
          ),
        ),
        horizontal: 0,
      ),
    ];
  }

  void _onSingleConceptLessonRequested() {
    final conceptId = SingleConceptLessonNotifier().requestedConceptId;
    if (conceptId == null || !mounted) return;
    _dismissShellOverlaysForSingleConceptLesson();
    setState(() {
      _pendingSingleConceptLessonId = conceptId;
      _pendingSingleConceptLessonKey++;
      _currentIndex = 2;
    });
    SingleConceptLessonNotifier().clear();
  }

  void _dismissShellOverlaysForSingleConceptLesson() {
    if (!mounted) return;
    _wideScreenScaffoldKey.currentState?.closeDrawer();
    _smallScreenScaffoldKey.currentState?.closeDrawer();
  }

  void _consumeSingleConceptLessonRequest() {
    if (!mounted) return;
    setState(() {
      _pendingSingleConceptLessonId = null;
    });
  }

  void _registerSessionExpiredHandler() {
    DateTime? lastSessionExpiredSnackAt;
    ApiClient.onSessionExpired = (failedAccessToken) {
      // Defer: 401 during another widget's build would call setState during build.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final ctx = context;
        final currentToken = await TokenStorage.getToken();
        // A stale 401 from a prior JWT must not log out a newer session.
        if (failedAccessToken != null &&
            currentToken != null &&
            failedAccessToken != currentToken) {
          return;
        }
        if (!mounted) return;
        final auth = Provider.of<AuthProvider>(ctx, listen: false);
        if (!auth.isLoggedIn && currentToken == null) {
          return;
        }
        final skipSnackBecauseAccountDeleted =
            auth.shouldSuppressSessionExpiredSnack;
        await auth.logout();
        if (!mounted) return;
        _clearSessionScopedStores(ctx);
        setState(() => _currentIndex = 3);
        if (skipSnackBecauseAccountDeleted) {
          return;
        }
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

  void _clearSessionScopedStores(BuildContext ctx) {
    try {
      Provider.of<UserNotificationStore>(ctx, listen: false).clear();
    } catch (_) {}
    try {
      Provider.of<CardProcessingStore>(ctx, listen: false).clearAll();
    } catch (_) {}
  }

  void _goToProfileTab() {
    setState(() => _currentIndex = 3);
  }

  void _goToCardsTab() {
    setState(() => _currentIndex = 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cardsScreenKey.currentState?.scrollToTop();
    });
  }

  void _startStartupLoadingCycle({required bool coldRestart}) {
    if (!mounted) return;
    _clearStartupPreloadTimers();
    _startupCycleColdRestart = coldRestart;
    _setStartupPreloadPhase(_StartupPreloadPhase.initial);

    if (coldRestart) {
      // Cold session: Learn first, then Cards, then Profile.
      _scheduleStartupPhaseTransition(
        delay: const Duration(milliseconds: 700),
        phase: _StartupPreloadPhase.stage1,
      );
      _scheduleStartupPhaseTransition(
        delay: const Duration(milliseconds: 1400),
        phase: _StartupPreloadPhase.stage2,
      );
      return;
    }

    // Interactive login: Cards first, then Learn, then Profile.
    _scheduleStartupPhaseTransition(
      delay: const Duration(milliseconds: 700),
      phase: _StartupPreloadPhase.stage1,
    );
    _scheduleStartupPhaseTransition(
      delay: const Duration(milliseconds: 1400),
      phase: _StartupPreloadPhase.stage2,
    );
  }

  void _scheduleStartupPhaseTransition({
    required Duration delay,
    required _StartupPreloadPhase phase,
  }) {
    final timer = Timer(delay, () {
      _setStartupPreloadPhase(phase);
    });
    _startupLoadTimers.add(timer);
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
          _forceInitialCardsLoad = false;
          break;
        case _StartupPreloadPhase.initial:
          _forceInitialProfileLoad = false;
          _forceInitialLearnLoad = _startupCycleColdRestart;
          _forceInitialCardsLoad = !_startupCycleColdRestart;
          _currentIndex = _startupCycleColdRestart ? 2 : 1;
          break;
        case _StartupPreloadPhase.stage1:
          if (_startupCycleColdRestart) {
            _forceInitialProfileLoad = false;
            _forceInitialLearnLoad = true;
            _forceInitialCardsLoad = true;
          } else {
            _forceInitialProfileLoad = true;
            _forceInitialLearnLoad = true;
            _forceInitialCardsLoad = true;
          }
          break;
        case _StartupPreloadPhase.stage2:
          _forceInitialProfileLoad = true;
          _forceInitialLearnLoad = true;
          _forceInitialCardsLoad = true;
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
    if (_currentIndex == 1) {
      StartupTrace.mark('cards_tab_selected');
    } else if (_currentIndex == 2) {
      StartupTrace.mark('learn_tab_selected');
    } else if (_currentIndex == 3) {
      StartupTrace.mark('profile_tab_selected');
    }
  }

  void _clearStartupPreloadTimers() {
    for (final timer in _startupLoadTimers) {
      timer.cancel();
    }
    _startupLoadTimers.clear();
  }

  List<Widget> _buildScreens(BuildContext scaffoldContext,
      void Function() onNavigateToProfile, int currentIndex) {
    final themeModeProvider =
        Provider.of<ThemeModeProvider>(context, listen: false);
    return [
      GenerateFlashcardsScreen(
          isCurrentTab: currentIndex == 0,
          onNavigateToProfile: onNavigateToProfile,
          onNavigateToCards: _goToCardsTab),
      CardsScreen(
        key: _cardsScreenKey,
        isCurrentTab: currentIndex == 1,
        forceInitialLoad: _forceInitialCardsLoad,
        onNavigateToProfile: onNavigateToProfile,
      ),
      LearnScreen(
        isCurrentTab: currentIndex == 2,
        forceInitialLoad: _forceInitialLearnLoad,
        onNavigateToProfile: _goToProfileTab,
        hasGrammarCatalogFeatures: _grammarCatalogHasFeatures == true,
        singleConceptLessonRequestId: _pendingSingleConceptLessonId,
        singleConceptLessonRequestKey: _pendingSingleConceptLessonKey,
        onSingleConceptLessonRequestConsumed:
            _consumeSingleConceptLessonRequest,
      ),
      ProfileScreen(
        key: const ValueKey('profile_screen'),
        isCurrentTab: currentIndex == 3,
        forceInitialLoad: _forceInitialProfileLoad,
        themeMode: themeModeProvider.themeMode,
        onThemeModeChanged: _setThemeMode,
      ),
    ];
  }

  void _onNotificationTap(HeavyTaskType type, Map<String, dynamic>? payload,
      BuildContext scaffoldContext) {
    if (type == HeavyTaskType.cardsDue) {
      setState(() {
        _currentIndex = 2; // Learn tab
      });
      Provider.of<UserCardsDataRefreshNotifier>(context, listen: false).request();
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
    // Switch to Dictionary for generateLemmas
    setState(() {
      _currentIndex = 1;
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
          assetNameFor: (category, periodType) =>
              'assets/images/trophies/${category}_$periodType.png',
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

  /// Same grouping key as TrophiesContent: languageCode_category_periodType. Returns the group that contains trophy [id].
  static List<Trophy>? _findTrophyGroupContaining(
      List<Trophy> trophies, int id) {
    final map = <String, List<Trophy>>{};
    for (final t in trophies) {
      final lang = t.languageCode ?? '';
      final key = '${lang}_${t.category}_${t.periodType}';
      map.putIfAbsent(key, () => []).add(t);
    }
    for (final group in map.values) {
      if (group.any((t) => t.id == id)) return group;
    }
    return null;
  }

  static const String _themeModeKey = 'theme_mode';

  Future<void> _loadThemePreference() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_themeModeKey);
    ThemeMode mode = ThemeMode.system;
    if (stored == 'light') {
      mode = ThemeMode.light;
    } else if (stored == 'dark') {
      mode = ThemeMode.dark;
    }
    if (mounted) {
      Provider.of<ThemeModeProvider>(context, listen: false).setThemeMode(mode);
    }
  }

  Future<void> _setThemeMode(ThemeMode value) async {
    final themeModeProvider =
        Provider.of<ThemeModeProvider>(context, listen: false);
    themeModeProvider.setThemeMode(value);
    final prefs = await SharedPreferences.getInstance();
    final key = value == ThemeMode.light
        ? 'light'
        : value == ThemeMode.dark
            ? 'dark'
            : 'system';
    await prefs.setString(_themeModeKey, key);
  }

  void _onBottomNavTap(int index) {
    final isCardsReselected = index == 1 && _currentIndex == 1;
    if (isCardsReselected) {
      _cardsScreenKey.currentState?.scrollToTop();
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
        if (!auth.isLoggedIn) {
          if (_grammarCatalogRequestedLearning != null ||
              _grammarCatalogHasFeatures != false) {
            _cancelGrammarCatalogAvailability();
          }
        }
        _refreshNotificationsOnColdStartIfNeeded(auth);
        final l10n = AppLocalizations.of(context)!;
        final needsLanguageSetup = _syncLanguageGateSplash(auth, languagesProvider);
        final List<String> screenTitles = [
          l10n.navCreate,
          l10n.navCards,
          l10n.navLearn,
          l10n.navProfile,
        ];
        final currentTitle = screenTitles[_currentIndex];

        final learning = auth.currentUser?.langLearning;
        final native = auth.currentUser?.langNative;
        if (auth.isLoggedIn && !auth.isInitializing && !needsLanguageSetup) {
          _maybeSyncGrammarCatalogAvailability(learning, native);
        } else if (auth.isLoggedIn &&
            (auth.isInitializing || needsLanguageSetup)) {
          if (_grammarCatalogRequestedLearning != null ||
              _grammarCatalogHasFeatures != false) {
            _cancelGrammarCatalogAvailability();
          }
        }

        final bottomNav = AppHomeBottomNav(
          currentIndex: _currentIndex,
          navPulseTicks: _navPulseTicks,
          onTap: _onBottomNavTap,
          l10n: l10n,
        );

        final content = PopScope(
          canPop: false,
          child: Builder(
            builder: (context) {
              final mediaQuery = MediaQuery.of(context);
              final screenWidth = mediaQuery.size.width;
              const breakpoint = 1024.0;
              final isWideScreen = screenWidth >= breakpoint;

              if (isWideScreen) {
                const maxWidth = 1400.0;
                return Scaffold(
                  key: _wideScreenScaffoldKey,
                  onDrawerChanged: _onStartDrawerChanged,
                  appBar: TopAppBar(
                    title: currentTitle,
                    currentIndex: _currentIndex,
                    onNavigationChanged: (int index) {
                      setState(() => _currentIndex = index);
                    },
                    showNavigation: true,
                    onLogoPressed: () {
                      _wideScreenScaffoldKey.currentState?.openDrawer();
                    },
                    actions: auth.isLoggedIn &&
                            !auth.isInitializing &&
                            auth.currentUser != null &&
                            !auth.currentUser!.needsLanguageSetup
                        ? _homeAppBarActions(context, auth)
                        : const [],
                  ),
                  drawer: InfoDrawer(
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
                      final contentWidth =
                          availableWidth < maxWidth ? availableWidth : maxWidth;
                      return Center(
                        child: SizedBox(
                          width: contentWidth,
                          child: IndexedStack(
                            index: _currentIndex,
                            children: _buildScreens(
                                context, _goToProfileTab, _currentIndex),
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
                  appBar: TopAppBar(
                    title: currentTitle,
                    showNavigation: false,
                    omitTitle: true,
                    onLogoPressed: () {
                      _smallScreenScaffoldKey.currentState?.openDrawer();
                    },
                    actions: auth.isLoggedIn &&
                            !auth.isInitializing &&
                            auth.currentUser != null &&
                            !auth.currentUser!.needsLanguageSetup
                        ? _homeAppBarActions(context, auth)
                        : const [],
                  ),
                  drawer: InfoDrawer(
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
                  body: IndexedStack(
                    index: _currentIndex,
                    children:
                        _buildScreens(context, _goToProfileTab, _currentIndex),
                  ),
                  bottomNavigationBar:
                      auth.isLoggedIn && !needsLanguageSetup ? bottomNav : null,
                );
              }
            },
          ),
        );
        return Stack(
          children: [
            content,
            if (!splashHold.isInitialPageReady)
              const Positioned.fill(child: AppSplashScreen()),
            if (needsLanguageSetup)
              const Positioned.fill(
                child: Material(
                  child: LanguageOnboardingScreen(),
                ),
              ),
          ],
        );
      },
    );
  }
}
