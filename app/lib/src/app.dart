import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/services/push_notification_service_firebase.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/features/shared/providers/theme_mode_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/app_router.dart';
import 'features/create/presentation/screens/create_screen.dart';
import 'features/learn/presentation/screens/learn_screen.dart';
import 'features/learn/presentation/controllers/single_concept_lesson_notifier.dart';
import 'features/dictionary/presentation/screens/dictionary_screen.dart';
import 'features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'features/dictionary/domain/paired_dictionary_item.dart';
import 'features/dictionary/data/dictionary_service.dart';
import 'features/topics/presentation/screens/topics_screen.dart';
import 'features/profile/presentation/screens/profile_screen.dart';
import 'features/shared/providers/auth_provider.dart';
import 'features/shared/providers/splash_hold_provider.dart';
import 'features/shared/providers/user_notification_store.dart';
import 'features/shared/providers/card_processing_store.dart';
import 'features/shared/domain/task_notification.dart';
import 'features/profile/presentation/widgets/trophy_detail_drawer.dart';
import 'features/profile/domain/trophy.dart';
import 'features/profile/data/trophy_service.dart';
import 'common_widgets/top_app_bar.dart';
import 'common_widgets/info_drawer.dart';
import 'common_widgets/notification_icon_button.dart';
import 'common_widgets/concept_drawer/concept_drawer.dart';
import 'common_widgets/concept_drawer/concept_delete.dart';
import 'common_widgets/app_snackbar.dart';
import 'common_widgets/app_splash_screen.dart';
import 'constants/app_colors.dart';
import 'constants/app_typography.dart';

class TalivoApp extends StatefulWidget {
  const TalivoApp({super.key});

  @override
  State<TalivoApp> createState() => _TalivoAppState();
}

class _TalivoAppState extends State<TalivoApp> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          final auth = Provider.of<AuthProvider>(context, listen: false);
          if (auth.isLoggedIn) {
            Provider.of<UserNotificationStore>(context, listen: false).refresh();
          }
        } catch (_) {}
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<AppLocaleProvider, ThemeModeProvider>(
      builder: (context, appLocaleProvider, themeModeProvider, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final screenWidth = constraints.maxWidth;
            final fontScale = AppTypography.getFontScale(screenWidth);
            final locale = appLocaleProvider.locale ?? defaultAppLocale;

            return MaterialApp.router(
              scaffoldMessengerKey: _scaffoldMessengerKey,
              title: 'Talivo',
              debugShowCheckedModeBanner: false,
              locale: locale,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              routerConfig: createAppRouter(),
              builder: (context, child) {
                final mediaQuery = MediaQuery.of(context);
                final deviceScale = mediaQuery.textScaler.scale(1.0);
                final effectiveScale =
                    deviceScale * AppTypography.relativeFontScaleFactor;
                return MediaQuery(
                  data: mediaQuery.copyWith(
                    textScaler: TextScaler.linear(effectiveScale),
                  ),
                  child: child!,
                );
              },
              theme: ThemeData(
                colorScheme: AppColors.lightColorScheme,
                scaffoldBackgroundColor: AppColors.lightBackground,
                useMaterial3: true,
                textTheme: AppTypography.getScaledTextTheme(
                  ThemeData.light(useMaterial3: true).textTheme,
                  scale: fontScale,
                ),
                navigationBarTheme: const NavigationBarThemeData(
                  indicatorColor: AppColors.lightNavBarIndicator,
                ),
              ),
              darkTheme: ThemeData(
                colorScheme: AppColors.darkColorScheme,
                scaffoldBackgroundColor: AppColors.darkBackground,
                useMaterial3: true,
                textTheme: AppTypography.getScaledTextTheme(
                  ThemeData.dark(useMaterial3: true).textTheme,
                  scale: fontScale,
                ),
                navigationBarTheme: const NavigationBarThemeData(
                  indicatorColor: AppColors.darkNavBarIndicator,
                ),
              ),
              themeMode: themeModeProvider.themeMode,
            );
          },
        );
      },
    );
  }
}

/// Home content for route `/`: tab navigation, drawers, and main screens.
class TalivoAppHome extends StatefulWidget {
  const TalivoAppHome({super.key});

  @override
  State<TalivoAppHome> createState() => _TalivoAppHomeState();
}

class _TalivoAppHomeState extends State<TalivoAppHome> {
  int _currentIndex = 0;
  int? _pendingSingleConceptLessonId;
  int _pendingSingleConceptLessonKey = 0;
  bool _initialTabScheduled = false;
  bool _didRefreshNotificationsOnColdStart = false;
  bool _didSetSplashReadyForLoggedOut = false;
  int? _previousUserIdForLogout;
  final GlobalKey<ScaffoldState> _wideScreenScaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<ScaffoldState> _smallScreenScaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    _loadThemePreference();
    _registerSessionExpiredHandler();
    _setupPushNotificationOpenHandling();
    SingleConceptLessonNotifier().addListener(_onSingleConceptLessonRequested);
  }

  @override
  void dispose() {
    SingleConceptLessonNotifier().removeListener(_onSingleConceptLessonRequested);
    super.dispose();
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
        FirebaseMessaging.instance.getInitialMessage().then((RemoteMessage? msg) {
          if (msg?.data['type'] == 'cards_due' && mounted) {
            setState(() => _currentIndex = 2);
          }
        });
      });
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage msg) {
        if (msg.data['type'] == 'cards_due' && mounted) {
          setState(() => _currentIndex = 2);
        }
      });
    } catch (_) {
      // Firebase not configured
    }
  }

  void _registerSessionExpiredHandler() {
    ApiClient.onSessionExpired = () {
      if (!mounted) return;
      final ctx = context;
      Provider.of<AuthProvider>(ctx, listen: false).logout();
      setState(() => _currentIndex = 4);
      final message = AppLocalizations.of(ctx)?.authSessionExpired ?? 'Session expired. Please log in again.';
      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(message)));
    };
  }

  void _goToProfileTab() {
    setState(() => _currentIndex = 4);
  }

  List<Widget> _buildScreens(BuildContext scaffoldContext, void Function() onNavigateToProfile, int currentIndex) {
    final themeModeProvider = Provider.of<ThemeModeProvider>(context, listen: false);
    return [
      GenerateFlashcardsScreen(isCurrentTab: currentIndex == 0, onNavigateToProfile: onNavigateToProfile),
      DictionaryScreen(isCurrentTab: currentIndex == 1, onNavigateToProfile: onNavigateToProfile),
      LearnScreen(
        isCurrentTab: currentIndex == 2,
        onNavigateToProfile: _goToProfileTab,
        singleConceptLessonRequestId: _pendingSingleConceptLessonId,
        singleConceptLessonRequestKey: _pendingSingleConceptLessonKey,
        onSingleConceptLessonRequestConsumed: _consumeSingleConceptLessonRequest,
      ),
      TopicsScreen(isCurrentTab: currentIndex == 3, onNavigateToProfile: onNavigateToProfile),
      ProfileScreen(
        key: const ValueKey('profile_screen'),
        isCurrentTab: currentIndex == 4,
        themeMode: themeModeProvider.themeMode,
        onThemeModeChanged: _setThemeMode,
      ),
    ];
  }

  Future<void> _handleConceptDrawerEdit(BuildContext scaffoldContext, PairedDictionaryItem? item, void Function()? onEditDoneWithoutRegen) async {
    if (item == null || !scaffoldContext.mounted) return;
    final result = await showEditConceptDrawer(scaffoldContext, item);
    if (result?.success != true || !scaffoldContext.mounted) return;
    if (result!.phraseChanged) {
      if (scaffoldContext.mounted) {
        AppSnackbar.showSuccessShort(scaffoldContext, 'You\'ll be notified when the card is updated.');
        Navigator.of(scaffoldContext).pop(); // close drawer only after save when phrase changed
      }
      final processingStore = Provider.of<CardProcessingStore>(scaffoldContext, listen: false);
      processingStore.addEditInProgress(item.conceptId);
      runPostEditRegenAndAudio(item).then((_) {
        if (scaffoldContext.mounted) {
          Provider.of<UserNotificationStore>(scaffoldContext, listen: false).refresh();
        }
      }).whenComplete(() {
        processingStore.removeEditInProgress(item.conceptId);
      });
    } else {
      onEditDoneWithoutRegen?.call();
      if (scaffoldContext.mounted) {
        AppSnackbar.showSuccessShort(scaffoldContext, 'Changes saved.');
      }
    }
  }

  Future<void> _handleConceptDrawerDelete(BuildContext scaffoldContext, PairedDictionaryItem? item) async {
    if (item == null || !scaffoldContext.mounted) return;
    final confirmed = await showDialog<bool>(
      context: scaffoldContext,
      builder: (_) => const DeleteDictionaryDialog(),
    );
    if (confirmed != true || !scaffoldContext.mounted) return;
    Navigator.of(scaffoldContext).pop(); // close concept drawer first
    try {
      await DictionaryService.instance.deleteConcept(conceptId: item.conceptId);
      if (scaffoldContext.mounted) {
        AppSnackbar.showSuccess(scaffoldContext, 'Concept deleted successfully');
      }
    } catch (e) {
      if (scaffoldContext.mounted) {
        AppSnackbar.showError(scaffoldContext, 'Failed to delete: $e');
      }
    }
  }

  void _onNotificationTap(HeavyTaskType type, Map<String, dynamic>? payload, BuildContext scaffoldContext) {
    if (type == HeavyTaskType.cardCreated || type == HeavyTaskType.cardEdited) {
      final id = payload?['conceptId'] as int?;
      if (id != null && scaffoldContext.mounted) {
        showConceptDrawer(
          scaffoldContext,
          conceptId: id,
          onEdit: (PairedDictionaryItem? item, void Function()? _) => _handleConceptDrawerEdit(scaffoldContext, item, _),
          onDelete: (PairedDictionaryItem? item) => _handleConceptDrawerDelete(scaffoldContext, item),
          onLearn: (PairedDictionaryItem? item) {
            if (item == null) return;
            Navigator.of(scaffoldContext).pop();
            SingleConceptLessonNotifier().request(item.conceptId);
          },
        );
      }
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
    // Switch to Dictionary for generateLemmas
    setState(() {
      _currentIndex = 1;
    });
  }

  /// Fetches current user's trophies, finds the group containing [trophyId], and opens the trophy detail drawer.
  Future<void> _openTrophyDrawerForNotification(BuildContext context, int trophyId) async {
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

  /// Same grouping key as TrophiesContent: languageCode_category_periodType. Returns the group that contains trophy [id].
  static List<Trophy>? _findTrophyGroupContaining(List<Trophy> trophies, int id) {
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
    final themeModeProvider = Provider.of<ThemeModeProvider>(context, listen: false);
    themeModeProvider.setThemeMode(value);
    final prefs = await SharedPreferences.getInstance();
    final key = value == ThemeMode.light
        ? 'light'
        : value == ThemeMode.dark
            ? 'dark'
            : 'system';
    await prefs.setString(_themeModeKey, key);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<AuthProvider, SplashHoldProvider>(
      builder: (context, auth, splashHold, _) {
        if (!auth.isInitializing && !_initialTabScheduled) {
          _initialTabScheduled = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() => _currentIndex = auth.isLoggedIn ? 2 : 4);
            }
          });
        }
        // When logged out, dismiss splash as soon as auth is ready.
        if (!auth.isInitializing && !auth.isLoggedIn && !_didSetSplashReadyForLoggedOut) {
          _didSetSplashReadyForLoggedOut = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Provider.of<SplashHoldProvider>(context, listen: false).setInitialPageReady(true);
            }
          });
        }
        // On any logout, reset splash state and move to Profile/Auth tab.
        final currentUserId = auth.currentUser?.id;
        if (_previousUserIdForLogout != null && currentUserId == null) {
          _previousUserIdForLogout = null;
          _didSetSplashReadyForLoggedOut = false;
          _currentIndex = 4;
          Provider.of<SplashHoldProvider>(context, listen: false).reset();
        } else if (currentUserId != null) {
          _previousUserIdForLogout = currentUserId;
          // Reset so the next logout can immediately mark splash ready again.
          _didSetSplashReadyForLoggedOut = false;
        }
        // Once auth is ready and user is logged in (cold start / restart), refresh notifications so bell shows unread count (Android & iOS).
        if (!auth.isInitializing && auth.isLoggedIn && !_didRefreshNotificationsOnColdStart) {
          _didRefreshNotificationsOnColdStart = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Provider.of<UserNotificationStore>(context, listen: false).refresh();
            }
          });
        }
        final l10n = AppLocalizations.of(context)!;
        final List<String> screenTitles = [
          l10n.navCreate,
          l10n.navDictionary,
          l10n.navLearn,
          l10n.navTopicIslands,
          l10n.navProfile,
        ];
        final currentTitle = screenTitles[_currentIndex];

        final bottomNav = NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (int index) {
            setState(() => _currentIndex = index);
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.edit_outlined),
              selectedIcon: const Icon(Icons.edit),
              label: l10n.navCreate,
            ),
            NavigationDestination(
              icon: const Icon(Icons.menu_book_outlined),
              selectedIcon: const Icon(Icons.menu_book),
              label: l10n.navDictionary,
            ),
            NavigationDestination(
              icon: const Icon(Icons.school_outlined),
              selectedIcon: const Icon(Icons.school),
              label: l10n.navLearn,
            ),
            NavigationDestination(
              icon: const Icon(Icons.folder_special_outlined),
              selectedIcon: const Icon(Icons.folder_special),
              label: l10n.navTopicIslands,
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline),
              selectedIcon: const Icon(Icons.person),
              label: l10n.navProfile,
            ),
          ],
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
                    actions: auth.isLoggedIn
                        ? [
                            NotificationIconButton(
                              onTapItem: (type, payload) => _onNotificationTap(type, payload, context),
                            ),
                          ]
                        : const [],
                  ),
                  drawer: const InfoDrawer(),
                  body: LayoutBuilder(
                    builder: (context, constraints) {
                      final availableWidth = constraints.maxWidth;
                      final contentWidth = availableWidth < maxWidth ? availableWidth : maxWidth;
                      return Center(
                        child: SizedBox(
                          width: contentWidth,
                          child: IndexedStack(
                            index: _currentIndex,
                            children: _buildScreens(context, _goToProfileTab, _currentIndex),
                          ),
                        ),
                      );
                    },
                  ),
                );
              } else {
                return Scaffold(
                  key: _smallScreenScaffoldKey,
                  appBar: TopAppBar(
                    title: currentTitle,
                    showNavigation: false,
                    onLogoPressed: () {
                      _smallScreenScaffoldKey.currentState?.openDrawer();
                    },
                    actions: auth.isLoggedIn
                        ? [
                            NotificationIconButton(
                              onTapItem: (type, payload) => _onNotificationTap(type, payload, context),
                            ),
                          ]
                        : const [],
                  ),
                  drawer: const InfoDrawer(),
                  body: IndexedStack(
                    index: _currentIndex,
                    children: _buildScreens(context, _goToProfileTab, _currentIndex),
                  ),
                  bottomNavigationBar: auth.isLoggedIn ? bottomNav : null,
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
          ],
        );
      },
    );
  }
}
