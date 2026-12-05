part of 'app_home.dart';

class _TalivoAppHomeState extends State<TalivoAppHome> {
  final List<int> _navPulseTicks = List<int>.filled(AppHomeTabIndex.count, 0);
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
  _StartupPreloadPhase _startupPreloadPhase = _StartupPreloadPhase.idle;
  final List<Timer> _startupLoadTimers = <Timer>[];
  StreamSubscription<PushData>? _foregroundPushSub;
  StreamSubscription<PushData>? _openedPushSub;
  final GlobalKey<ScaffoldState> _wideScreenScaffoldKey =
      GlobalKey<ScaffoldState>();
  final GlobalKey<ScaffoldState> _smallScreenScaffoldKey =
      GlobalKey<ScaffoldState>();
  final GlobalKey<CardsScreenState> _cardsScreenKey =
      GlobalKey<CardsScreenState>();
  final GlobalKey<CourseScreenState> _courseScreenKey =
      GlobalKey<CourseScreenState>();
  final GlobalKey<ChatScreenState> _chatScreenKey =
      GlobalKey<ChatScreenState>();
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
    _loadThemePreference();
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

  @override
  void dispose() {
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

  CefrTrackKind? _hubTrackKind(int index) {
    switch (index) {
      case AppHomeTabIndex.cards:
        return CefrTrackKind.vocabulary;
      case AppHomeTabIndex.guide:
        return CefrTrackKind.theory;
      case AppHomeTabIndex.chat:
        return CefrTrackKind.communication;
      default:
        return null;
    }
  }

  Widget? _hubLevelBadge(int index, {String? languageCode}) {
    final kind = _hubTrackKind(index);
    if (kind == null) return null;
    return CefrHubTrack(
      key: ValueKey<String>('${kind.name}|${languageCode ?? ''}'),
      kind: kind,
      onDark: true,
    );
  }

  /// Centered hub title between logo and language picker (narrow home shell).
  Widget _hubAppBarTitle(AppLocalizations l10n, int index) {
    switch (index) {
      case AppHomeTabIndex.cards:
        return HubAppBarTitle(
          title: l10n.navCards,
          brand: l10n.cefrTrackVocabularyTitle,
          kind: CefrTrackKind.vocabulary,
        );
      case AppHomeTabIndex.guide:
        return HubAppBarTitle(
          title: l10n.navCourse,
          brand: l10n.cefrTrackTheoryTitle,
          kind: CefrTrackKind.theory,
        );
      case AppHomeTabIndex.chat:
        return HubAppBarTitle(
          title: l10n.navChat,
          brand: l10n.cefrTrackCommunicationTitle,
          kind: CefrTrackKind.communication,
        );
      default:
        return Text(
          l10n.navProfile,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: Colors.white,
          ),
        );
    }
  }

  void _onSingleConceptLessonRequested() {
    final conceptId = SingleConceptLessonNotifier().requestedConceptId;
    if (conceptId == null || !mounted) return;
    _dismissShellOverlaysForSingleConceptLesson();
    setState(() {
      _pendingSingleConceptLessonId = conceptId;
      _pendingSingleConceptLessonKey++;
      _currentIndex = AppHomeTabIndex.cards;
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
    ApiClient.onSessionExpired = () {
      // Defer: 401 during another widget's build would call setState during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = context;
        final auth = Provider.of<AuthProvider>(ctx, listen: false);
        final skipSnackBecauseAccountDeleted =
            auth.shouldSuppressSessionExpiredSnack;
        auth.logout();
        setState(() => _currentIndex = AppHomeTabIndex.profile);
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

  void _goToProfileTab() {
    setState(() => _currentIndex = AppHomeTabIndex.profile);
  }

  void _startStartupLoadingCycle() {
    if (!mounted) return;
    _clearStartupPreloadTimers();
    // Only the visible tab loads now. Guide / Talks / Profile otherwise wait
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
          _currentIndex = AppHomeTabIndex.cards;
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
    } else if (_currentIndex == AppHomeTabIndex.guide) {
      StartupTrace.mark('guide_tab_selected');
    } else if (_currentIndex == AppHomeTabIndex.chat) {
      StartupTrace.mark('chat_tab_selected');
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

  List<Widget> _buildScreens(BuildContext scaffoldContext,
      void Function() onNavigateToProfile, int currentIndex) {
    final themeModeProvider =
        Provider.of<ThemeModeProvider>(context, listen: false);
    return [
      CardsScreen(
        key: _cardsScreenKey,
        isCurrentTab: currentIndex == AppHomeTabIndex.cards,
        forceInitialLoad: _forceInitialLearnLoad,
        onNavigateToProfile: onNavigateToProfile,
        singleConceptLessonRequestId: _pendingSingleConceptLessonId,
        singleConceptLessonRequestKey: _pendingSingleConceptLessonKey,
        onSingleConceptLessonRequestConsumed:
            _consumeSingleConceptLessonRequest,
      ),
      CourseScreen(
        key: _courseScreenKey,
        isCurrentTab: currentIndex == AppHomeTabIndex.guide,
      ),
      ChatScreen(
        key: _chatScreenKey,
        isCurrentTab: currentIndex == AppHomeTabIndex.chat,
      ),
      ProfileScreen(
        key: _profileScreenKey,
        isCurrentTab: currentIndex == AppHomeTabIndex.profile,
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
        _currentIndex = AppHomeTabIndex.cards;
      });
      Provider.of<UserCardsDataRefreshNotifier>(context, listen: false)
          .request();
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
    if (index == _currentIndex) {
      if (index == AppHomeTabIndex.cards) {
        _cardsScreenKey.currentState?.scrollToTop();
      } else if (index == AppHomeTabIndex.guide) {
        _courseScreenKey.currentState?.scrollToTop();
      } else if (index == AppHomeTabIndex.chat) {
        _chatScreenKey.currentState?.scrollToTop();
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
        final needsLanguageSetup =
            _syncLanguageGateSplash(auth, languagesProvider);
        final List<String> screenTitles = [
          l10n.navCards,
          l10n.navCourse,
          l10n.navChat,
          l10n.navProfile,
        ];
        final currentTitle = screenTitles[_currentIndex];
        final hubAppBarTitle = _hubAppBarTitle(l10n, _currentIndex);
        final screens = _buildScreens(context, _goToProfileTab, _currentIndex);

        final bottomNav = AppHomeBottomNav(
          currentIndex: _currentIndex,
          navPulseTicks: _navPulseTicks,
          onTap: _onBottomNavTap,
          l10n: l10n,
        );

        final content = ScaffoldDrawerDragLockScope(
          controller: _drawerDragLock,
          child: PopScope(
            canPop: false,
            child: ListenableBuilder(
              listenable: chatKeyboardInsetOverride,
              builder: (context, _) {
                final override = chatKeyboardInsetOverride.value;
                final child = Builder(
                  builder: (context) {
                    final screenWidth = MediaQuery.sizeOf(context).width;
                    const breakpoint = 1024.0;
                    final isWideScreen = screenWidth >= breakpoint;

                    if (isWideScreen) {
                      const maxWidth = 1400.0;
                      return Scaffold(
                        key: _wideScreenScaffoldKey,
                        onDrawerChanged: _onStartDrawerChanged,
                        drawerEnableOpenDragGesture:
                            _drawerDragLock.dragEnabled,
                        appBar: TopAppBar(
                          title: currentTitle,
                          currentIndex: _currentIndex,
                          onNavigationChanged: _onBottomNavTap,
                          showNavigation: true,
                          titleAccessory: auth.isLoggedIn &&
                                  !auth.isInitializing &&
                                  auth.currentUser != null &&
                                  !auth.currentUser!.needsLanguageSetup
                              ? _hubLevelBadge(
                                  _currentIndex,
                                  languageCode:
                                      auth.currentUser?.langLearning,
                                )
                              : null,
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
                            final contentWidth = availableWidth < maxWidth
                                ? availableWidth
                                : maxWidth;
                            return Center(
                              child: SizedBox(
                                width: contentWidth,
                                child: IndexedStack(
                                  index: _currentIndex,
                                  children: screens,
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
                        drawerEnableOpenDragGesture:
                            _drawerDragLock.dragEnabled,
                        appBar: TopAppBar(
                          title: currentTitle,
                          titleWidget: hubAppBarTitle,
                          showNavigation: false,
                          omitTitle: false,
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
                          children: screens,
                        ),
                        bottomNavigationBar:
                            auth.isLoggedIn && !needsLanguageSetup
                                ? bottomNav
                                : null,
                      );
                    }
                  },
                );
                if (override == null) return child;
                return MediaQuery(
                  data: mediaQueryWithKeyboardInset(
                    MediaQuery.of(context),
                    override,
                  ),
                  child: child,
                );
              },
            ),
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
