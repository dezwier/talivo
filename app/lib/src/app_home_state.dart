part of 'app_home.dart';

class _TalivoAppHomeState extends State<TalivoAppHome> {
  final List<int> _navPulseTicks = List<int>.filled(4, 0);
  int _currentIndex = 0;
  int? _pendingSingleConceptLessonId;
  int _pendingSingleConceptLessonKey = 0;
  bool _initialTabScheduled = false;
  bool _didRefreshNotificationsOnColdStart = false;
  bool _didSetSplashReadyForLoggedOut = false;
  bool _didSetSplashReadyForLanguageGate = false;
  int? _previousUserIdForLogout;
  int? _previousUserIdForStartup;
  bool _forceInitialProfileLoad = false;
  bool _forceInitialLearnLoad = false;
  bool _forceInitialCardsLoad = false;
  bool _didRunColdRestartCycle = false;
  bool _wasAuthInitializing = true;
  StreamSubscription<RemoteMessage>? _foregroundPushSub;
  final GlobalKey<ScaffoldState> _wideScreenScaffoldKey =
      GlobalKey<ScaffoldState>();
  final GlobalKey<ScaffoldState> _smallScreenScaffoldKey =
      GlobalKey<ScaffoldState>();
  final GlobalKey<CardsScreenState> _cardsScreenKey =
      GlobalKey<CardsScreenState>();

  final ScrollController _grammarCatalogScrollController = ScrollController();
  final ScrollController _infoDrawerScrollController = ScrollController();
  final GlobalKey<NavigatorState> _grammarDrawerNavigatorKey =
      GlobalKey<NavigatorState>();

  /// Persisted while the shell lives — drawer subtrees are disposed when closed.
  double _infoDrawerScrollOffset = 0;
  double _grammarCatalogScrollOffset = 0;
  final Set<String> _infoDrawerExpandedSectionKeys = <String>{};
  GrammarCatalogGroupBy _grammarDrawerGroupBy = GrammarCatalogGroupBy.category;
  final Set<String> _grammarDrawerExpandedGroupKeys = <String>{};
  int? _grammarDrawerOpenArticleCatalogId;
  String? _lastGrammarLearningLang;
  String? _lastGrammarNativeLang;

  /// `null` while checking the API; `false` when none or error; `true` when the catalog has entries.
  bool? _grammarCatalogHasFeatures;
  String? _grammarCatalogRequestedLearning;
  String? _grammarCatalogRequestedNative;
  int _grammarCatalogAvailabilitySeq = 0;

  void _closeGrammarEndDrawerIfOpen() {
    _wideScreenScaffoldKey.currentState?.closeEndDrawer();
    _smallScreenScaffoldKey.currentState?.closeEndDrawer();
  }

  void _cancelGrammarCatalogAvailability() {
    final hadWork = _grammarCatalogRequestedLearning != null ||
        _grammarCatalogHasFeatures != false;
    _grammarCatalogAvailabilitySeq++;
    _grammarCatalogRequestedLearning = null;
    _grammarCatalogRequestedNative = null;
    if (!hadWork) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _closeGrammarEndDrawerIfOpen();
      setState(() => _grammarCatalogHasFeatures = false);
    });
  }

  void _maybeSyncGrammarCatalogAvailability(String? learning, String? native) {
    if (learning == null ||
        learning.isEmpty ||
        native == null ||
        native.isEmpty) {
      _cancelGrammarCatalogAvailability();
      return;
    }
    if (_grammarCatalogRequestedLearning == learning &&
        _grammarCatalogRequestedNative == native) {
      return;
    }
    _grammarCatalogRequestedLearning = learning;
    _grammarCatalogRequestedNative = native;
    _grammarCatalogAvailabilitySeq++;
    final seq = _grammarCatalogAvailabilitySeq;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || seq != _grammarCatalogAvailabilitySeq) return;
      _closeGrammarEndDrawerIfOpen();
      setState(() => _grammarCatalogHasFeatures = null);
      try {
        final features = await GrammarCatalogService.getFeatures(
          learningLanguageCode: learning,
          nativeLanguageCode: native,
        );
        if (!mounted || seq != _grammarCatalogAvailabilitySeq) return;
        if (features.isEmpty) {
          _closeGrammarEndDrawerIfOpen();
        }
        setState(() => _grammarCatalogHasFeatures = features.isNotEmpty);
      } catch (_) {
        if (!mounted || seq != _grammarCatalogAvailabilitySeq) return;
        _closeGrammarEndDrawerIfOpen();
        setState(() => _grammarCatalogHasFeatures = false);
      }
    });
  }

  void _persistInfoScrollOffset() {
    final c = _infoDrawerScrollController;
    if (c.hasClients) {
      _infoDrawerScrollOffset = c.offset;
    }
  }

  void _persistGrammarScrollOffset() {
    final c = _grammarCatalogScrollController;
    if (c.hasClients) {
      _grammarCatalogScrollOffset = c.offset;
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

  void _restoreGrammarDrawerScroll() {
    void jump() {
      if (!mounted) return;
      _clampJumpScroll(
          _grammarCatalogScrollController, _grammarCatalogScrollOffset);
    }

    // Drawer content is rebuilt from scratch when opened; accordions and list
    // extents settle over a frame or two — repeat jump so the offset is not
    // clamped to a too-small extent.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      jump();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        jump();
        WidgetsBinding.instance.addPostFrameCallback((_) => jump());
      });
    });
    Future<void>.delayed(const Duration(milliseconds: 48), jump);
  }

  void _onStartDrawerChanged(bool isOpened) {
    if (isOpened) {
      _restoreInfoDrawerScroll();
    }
  }

  void _onEndDrawerChanged(bool isOpened) {
    if (isOpened) {
      _restoreGrammarDrawerScroll();
    }
  }

  /// Opens the shell [Scaffold] end drawer (same mechanism as [InfoDrawer]).
  void _openGrammarCatalogDrawer() {
    final isLoggedIn = Provider.of<AuthProvider>(context, listen: false).isLoggedIn;
    if (!isLoggedIn || _grammarCatalogHasFeatures != true) return;
    final wide = _wideScreenScaffoldKey.currentState;
    if (wide != null) {
      wide.openEndDrawer();
      return;
    }
    _smallScreenScaffoldKey.currentState?.openEndDrawer();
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
    _grammarCatalogScrollController.addListener(_persistGrammarScrollOffset);
  }

  @override
  void dispose() {
    SingleConceptLessonNotifier()
        .removeListener(_onSingleConceptLessonRequested);
    _infoDrawerScrollController.removeListener(_persistInfoScrollOffset);
    _grammarCatalogScrollController.removeListener(_persistGrammarScrollOffset);
    _grammarCatalogScrollController.dispose();
    _infoDrawerScrollController.dispose();
    _foregroundPushSub?.cancel();
    super.dispose();
  }

  /// Foreground FCM: refresh notification store so the bell stays in sync without app restart.
  void _setupForegroundNotificationRefresh() {
    if (kIsWeb) return;
    try {
      _foregroundPushSub = FirebaseMessaging.onMessage.listen((RemoteMessage msg) {
        final type = msg.data['type']?.toString() ?? '';
        if (!_notificationPushTypeRefreshesStore(type)) return;
        if (!mounted) return;
        final auth = Provider.of<AuthProvider>(context, listen: false);
        final uid = auth.currentUser?.id;
        if (uid == null) return;
        Provider.of<UserNotificationStore>(context, listen: false)
            .refreshInBackground(authenticatedUserId: uid);
      });
    } catch (_) {
      // Firebase not configured
    }
  }

  static bool _notificationPushTypeRefreshesStore(String type) {
    if (type == 'daily_reminder') return false;
    if (type == 'cards_due' ||
        type == 'card_ready' ||
        type == 'card_edit' ||
        type == 'batch_ready' ||
        type == 'trophy_awarded') {
      return true;
    }
    if (type.startsWith('topic_share_request_')) return true;
    if (type == 'friend_request_received' || type == 'friend_request_accepted') {
      return true;
    }
    return false;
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
          padding: EdgeInsets.only(right: 8),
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
    setState(() {
      _pendingSingleConceptLessonId = conceptId;
      _pendingSingleConceptLessonKey++;
      _currentIndex = 2;
    });
    SingleConceptLessonNotifier().clear();
  }

  void _consumeSingleConceptLessonRequest() {
    if (!mounted) return;
    setState(() {
      _pendingSingleConceptLessonId = null;
    });
  }

  /// When user opens app from a push (cold start or background), navigate to the right tab.
  void _setupPushNotificationOpenHandling() {
    if (kIsWeb) return;
    try {
      PushNotificationService.init().then((_) {
        FirebaseMessaging.instance
            .getInitialMessage()
            .then((RemoteMessage? msg) {
          if (msg?.data['type'] == 'cards_due' && mounted) {
            setState(() => _currentIndex = 2);
          } else if (msg?.data['type']?.toString().startsWith('topic_share_request_') == true && mounted) {
            final rawTopicId = msg?.data['topic_id'];
            final topicId = rawTopicId != null ? int.tryParse(rawTopicId.toString()) : null;
            final topicName = msg?.data['topic_name']?.toString();
            final actorUsername = msg?.data['actor_username']?.toString();
            final rawActorUserId = msg?.data['actor_user_id'];
            final actorUserId = rawActorUserId != null
                ? int.tryParse(rawActorUserId.toString())
                : null;
            if (topicId != null) {
              _openTopicDrawerFromNotification(
                context,
                topicId,
                topicName: topicName,
                actorUserId: actorUserId,
                actorUsername: actorUsername,
              );
            }
          }
        });
      });
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage msg) {
        if (msg.data['type'] == 'cards_due' && mounted) {
          setState(() => _currentIndex = 2);
        } else if (msg.data['type'].toString().startsWith('topic_share_request_') && mounted) {
          final rawTopicId = msg.data['topic_id'];
          final topicId = rawTopicId != null ? int.tryParse(rawTopicId.toString()) : null;
          final topicName = msg.data['topic_name']?.toString();
          final actorUsername = msg.data['actor_username']?.toString();
          final rawActorUserId = msg.data['actor_user_id'];
          final actorUserId = rawActorUserId != null
              ? int.tryParse(rawActorUserId.toString())
              : null;
          if (topicId != null) {
            _openTopicDrawerFromNotification(
              context,
              topicId,
              topicName: topicName,
              actorUserId: actorUserId,
              actorUsername: actorUsername,
            );
          }
        }
      });
    } catch (_) {
      // Firebase not configured
    }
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

  void _goToProfileTab() {
    setState(() => _currentIndex = 3);
  }

  void _startStartupLoadingCycle({required bool coldRestart}) {
    if (!mounted) return;
    setState(() {
      _forceInitialProfileLoad = coldRestart ? false : true;
      _forceInitialLearnLoad = coldRestart ? true : false;
      _forceInitialCardsLoad = false;
      _currentIndex = coldRestart ? 2 : 3;
    });
    Future<void>.delayed(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      setState(() {
        _forceInitialProfileLoad = true;
        _forceInitialLearnLoad = true;
        _forceInitialCardsLoad = true;
      });
    });
  }

  List<Widget> _buildScreens(BuildContext scaffoldContext,
      void Function() onNavigateToProfile, int currentIndex) {
    final themeModeProvider =
        Provider.of<ThemeModeProvider>(context, listen: false);
    return [
      GenerateFlashcardsScreen(
          isCurrentTab: currentIndex == 0,
          onNavigateToProfile: onNavigateToProfile),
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
        onOpenGrammarCatalog: _grammarCatalogHasFeatures == true
            ? _openGrammarCatalogDrawer
            : null,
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
    if (type == HeavyTaskType.cardCreated || type == HeavyTaskType.cardEdited) {
      setState(() {
        _currentIndex = 1; // Cards tab
      });
      return;
    }
    if (type == HeavyTaskType.cardsDue) {
      setState(() {
        _currentIndex = 2; // Learn tab
      });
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
      createdByUsername: (actorUsername ?? '').trim().isEmpty
          ? null
          : actorUsername!.trim(),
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
  }
  ) async {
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
    return Consumer2<AuthProvider, SplashHoldProvider>(
      builder: (context, auth, splashHold, _) {
        if (!auth.isInitializing && !_initialTabScheduled) {
          _initialTabScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() => _currentIndex = auth.isLoggedIn ? 2 : 3);
            }
          });
        }
        // When logged out, dismiss splash as soon as auth is ready.
        if (!auth.isInitializing &&
            !auth.isLoggedIn &&
            !_didSetSplashReadyForLoggedOut) {
          _didSetSplashReadyForLoggedOut = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Provider.of<SplashHoldProvider>(context, listen: false)
                  .setInitialPageReady(true);
            }
          });
        }
        // On any logout, reset splash state and move to Profile/Auth tab.
        final currentUserId = auth.currentUser?.id;
        final justLoggedIn =
            _previousUserIdForStartup == null && currentUserId != null;
        if (justLoggedIn) {
          final isColdRestartLogin =
              !_didRunColdRestartCycle && _wasAuthInitializing;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _startStartupLoadingCycle(coldRestart: isColdRestartLogin);
          });
          _didRunColdRestartCycle = true;
        }
        _previousUserIdForStartup = currentUserId;
        _wasAuthInitializing = auth.isInitializing;
        if (_previousUserIdForLogout != null && currentUserId == null) {
          _previousUserIdForLogout = null;
          _previousUserIdForStartup = null;
          _didRunColdRestartCycle = false;
          _didRefreshNotificationsOnColdStart = false;
          _forceInitialProfileLoad = false;
          _forceInitialLearnLoad = false;
          _forceInitialCardsLoad = false;
          _didSetSplashReadyForLoggedOut = false;
          _currentIndex = 3;
          Provider.of<SplashHoldProvider>(context, listen: false).reset();
        } else if (currentUserId != null) {
          _previousUserIdForLogout = currentUserId;
          // Reset so the next logout can immediately mark splash ready again.
          _didSetSplashReadyForLoggedOut = false;
        }
        if (!auth.isLoggedIn) {
          if (_grammarCatalogRequestedLearning != null ||
              _grammarCatalogHasFeatures != false) {
            _cancelGrammarCatalogAvailability();
          }
        }
        // Once auth is ready and user is logged in (cold start / restart), refresh notifications so bell shows unread count (Android & iOS).
        if (!auth.isInitializing &&
            auth.isLoggedIn &&
            !_didRefreshNotificationsOnColdStart) {
          _didRefreshNotificationsOnColdStart = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final authNow = Provider.of<AuthProvider>(context, listen: false);
            final uid = authNow.currentUser?.id;
            if (uid == null) return;
            final store =
                Provider.of<UserNotificationStore>(context, listen: false);
            Future.microtask(() async {
              await store.hydrate(uid);
              store.refreshInBackground(authenticatedUserId: uid);
            });
          });
        }
        final l10n = AppLocalizations.of(context)!;
        final needsLanguageSetup = !auth.isInitializing &&
            auth.isLoggedIn &&
            auth.currentUser != null &&
            auth.currentUser!.needsLanguageSetup;
        if (!auth.isInitializing &&
            needsLanguageSetup &&
            !_didSetSplashReadyForLanguageGate) {
          _didSetSplashReadyForLanguageGate = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Provider.of<SplashHoldProvider>(context, listen: false)
                  .setInitialPageReady(true);
            }
          });
        }
        if (!needsLanguageSetup) {
          _didSetSplashReadyForLanguageGate = false;
        }
        final List<String> screenTitles = [
          l10n.navCreate,
          l10n.navCards,
          l10n.navLearn,
          l10n.navProfile,
        ];
        final currentTitle = screenTitles[_currentIndex];

        final learning = auth.currentUser?.langLearning;
        final native = auth.currentUser?.langNative;
        if (_lastGrammarLearningLang != null &&
            _lastGrammarNativeLang != null &&
            (learning != _lastGrammarLearningLang ||
                native != _lastGrammarNativeLang)) {
          _grammarDrawerOpenArticleCatalogId = null;
          _grammarCatalogScrollOffset = 0;
          _grammarDrawerExpandedGroupKeys.clear();
          _grammarDrawerGroupBy = GrammarCatalogGroupBy.category;
        }
        _lastGrammarLearningLang = learning;
        _lastGrammarNativeLang = native;

        if (auth.isLoggedIn &&
            !auth.isInitializing &&
            !needsLanguageSetup) {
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
                    onEndDrawerChanged: _onEndDrawerChanged,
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
                  endDrawer: auth.isLoggedIn && _grammarCatalogHasFeatures == true
                      ? GrammarCatalogEndDrawer(
                          scrollController: _grammarCatalogScrollController,
                          navigatorKey: _grammarDrawerNavigatorKey,
                          learningLanguageCode: auth.currentUser?.langLearning,
                          nativeLanguageCode: auth.currentUser?.langNative,
                          groupBy: _grammarDrawerGroupBy,
                          onGroupByChanged: (g) {
                            if (_grammarDrawerGroupBy == g) return;
                            setState(() => _grammarDrawerGroupBy = g);
                          },
                          expandedGroupKeys: _grammarDrawerExpandedGroupKeys,
                          onExpandedGroupKeysChanged: (next) {
                            if (_grammarDrawerExpandedGroupKeys.length == next.length &&
                                _grammarDrawerExpandedGroupKeys.containsAll(next)) {
                              return;
                            }
                            setState(() {
                              _grammarDrawerExpandedGroupKeys
                                ..clear()
                                ..addAll(next);
                            });
                          },
                          restoreArticleCatalogId:
                              _grammarDrawerOpenArticleCatalogId,
                          onOpenArticleCatalogIdChanged: (id) => setState(
                              () => _grammarDrawerOpenArticleCatalogId = id),
                        )
                      : null,
                  endDrawerEnableOpenDragGesture: _grammarCatalogHasFeatures == true,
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
                  onEndDrawerChanged: _onEndDrawerChanged,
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
                  endDrawer: auth.isLoggedIn && _grammarCatalogHasFeatures == true
                      ? GrammarCatalogEndDrawer(
                          scrollController: _grammarCatalogScrollController,
                          navigatorKey: _grammarDrawerNavigatorKey,
                          learningLanguageCode: auth.currentUser?.langLearning,
                          nativeLanguageCode: auth.currentUser?.langNative,
                          groupBy: _grammarDrawerGroupBy,
                          onGroupByChanged: (g) {
                            if (_grammarDrawerGroupBy == g) return;
                            setState(() => _grammarDrawerGroupBy = g);
                          },
                          expandedGroupKeys: _grammarDrawerExpandedGroupKeys,
                          onExpandedGroupKeysChanged: (next) {
                            if (_grammarDrawerExpandedGroupKeys.length == next.length &&
                                _grammarDrawerExpandedGroupKeys.containsAll(next)) {
                              return;
                            }
                            setState(() {
                              _grammarDrawerExpandedGroupKeys
                                ..clear()
                                ..addAll(next);
                            });
                          },
                          restoreArticleCatalogId:
                              _grammarDrawerOpenArticleCatalogId,
                          onOpenArticleCatalogIdChanged: (id) => setState(
                              () => _grammarDrawerOpenArticleCatalogId = id),
                        )
                      : null,
                  endDrawerEnableOpenDragGesture: _grammarCatalogHasFeatures == true,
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
