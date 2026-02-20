import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'features/create/presentation/screens/create_screen.dart';
import 'features/learn/presentation/screens/learn_screen.dart';
import 'features/dictionary/presentation/screens/dictionary_screen.dart';
import 'features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'features/dictionary/domain/paired_dictionary_item.dart';
import 'features/dictionary/data/dictionary_service.dart';
import 'features/topics/presentation/screens/topics_screen.dart';
import 'features/profile/presentation/screens/profile_screen.dart';
import 'features/shared/providers/auth_provider.dart';
import 'features/shared/providers/topics_provider.dart';
import 'features/shared/providers/task_notification_store.dart';
import 'features/shared/providers/card_processing_store.dart';
import 'features/shared/domain/task_notification.dart';
import 'features/shared/domain/topic.dart';
import 'features/shared/domain/user_notification.dart';
import 'features/shared/data/topic_service.dart';
import 'features/profile/presentation/widgets/topic_drawer.dart';
import 'common_widgets/top_app_bar.dart';
import 'common_widgets/info_drawer.dart';
import 'common_widgets/notification_icon_button.dart';
import 'common_widgets/concept_drawer/concept_drawer.dart';
import 'common_widgets/concept_drawer/concept_delete.dart';
import 'common_widgets/app_snackbar.dart';
import 'constants/app_colors.dart';
import 'constants/app_typography.dart';

class TalivoApp extends StatefulWidget {
  const TalivoApp({super.key});

  @override
  State<TalivoApp> createState() => _TalivoAppState();
}

class _TalivoAppState extends State<TalivoApp> {
  int _currentIndex = 0;
  bool _isDarkMode = false;
  bool _initialTabScheduled = false;
  final GlobalKey<ScaffoldState> _wideScreenScaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<ScaffoldState> _smallScreenScaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    _loadThemePreference();
    _registerSessionExpiredHandler();
  }

  /// On 401, clear auth and show "Session expired" then switch to Profile (login) tab.
  /// Uses _scaffoldMessengerKey because TalivoApp's context is above MaterialApp and has no ScaffoldMessenger.
  void _registerSessionExpiredHandler() {
    ApiClient.onSessionExpired = () {
      if (!mounted) return;
      final ctx = context;
      Provider.of<AuthProvider>(ctx, listen: false).logout();
      setState(() => _currentIndex = 4);
      final message = AppLocalizations.of(ctx)?.authSessionExpired ?? 'Session expired. Please log in again.';
      _scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(content: Text(message)));
    };
  }

  void _goToProfileTab() {
    setState(() => _currentIndex = 4);
  }

  List<Widget> _buildScreens(BuildContext scaffoldContext, void Function() onNavigateToProfile, int currentIndex) {
    return [
      GenerateFlashcardsScreen(isCurrentTab: currentIndex == 0, onNavigateToProfile: onNavigateToProfile),
      DictionaryScreen(isCurrentTab: currentIndex == 1, onNavigateToProfile: onNavigateToProfile),
      LearnScreen(isCurrentTab: currentIndex == 2, onNavigateToProfile: _goToProfileTab),
      TopicsScreen(isCurrentTab: currentIndex == 3, onNavigateToProfile: onNavigateToProfile),
      ProfileScreen(
        key: const ValueKey('profile_screen'),
        isCurrentTab: currentIndex == 4,
        isDarkMode: _isDarkMode,
        onDarkModeChanged: _toggleDarkMode,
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
      final store = Provider.of<TaskNotificationStore>(scaffoldContext, listen: false);
      final processingStore = Provider.of<CardProcessingStore>(scaffoldContext, listen: false);
      processingStore.addEditInProgress(item.conceptId);
      final notificationTitle = AppLocalizations.of(scaffoldContext)!.notificationCardUpdated;
      runPostEditRegenAndAudio(item).then((_) {
        store.addCompleted(
          HeavyTaskType.cardEdited,
          title: notificationTitle,
          payload: {'conceptId': item.conceptId, 'conceptTerm': item.conceptTerm ?? ''},
        );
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
        );
      }
      return;
    }
    // Switch to Dictionary for generateLemmas
    setState(() {
      _currentIndex = 1;
    });
  }

  Future<void> _onUserNotificationTap(UserNotificationItem item, BuildContext scaffoldContext) async {
    final auth = Provider.of<AuthProvider>(scaffoldContext, listen: false);
    final currentUser = auth.currentUser;
    if (currentUser == null || !scaffoldContext.mounted) return;
    final topicsProvider = Provider.of<TopicsProvider>(scaffoldContext, listen: false);
    Topic? topic;
    for (final t in topicsProvider.topics) {
      if (t.id == item.topicId) {
        topic = t;
        break;
      }
    }
    if (topic == null) {
      topic = await TopicService.getTopic(item.topicId);
    }
    if (!scaffoldContext.mounted) return;
    if (topic == null) {
      AppSnackbar.showError(scaffoldContext, 'Topic not found');
      return;
    }
    showTopicDrawer(
      context: scaffoldContext,
      topic: topic,
      currentUser: currentUser,
    );
  }

  Future<void> _loadThemePreference() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _isDarkMode = prefs.getBool('dark_mode') ?? false;
    });
  }

  Future<void> _toggleDarkMode(bool value) async {
    setState(() {
      _isDarkMode = value;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark_mode', value);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppLocaleProvider>(
      builder: (context, appLocaleProvider, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            // Get screen width for responsive font scaling
            final screenWidth = constraints.maxWidth;
            final fontScale = AppTypography.getFontScale(screenWidth);
            final locale = appLocaleProvider.locale ?? defaultAppLocale;

            return MaterialApp(
              scaffoldMessengerKey: _scaffoldMessengerKey,
              title: 'Talivo',
              debugShowCheckedModeBanner: false,
              locale: locale,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) {
            // Respect device font size (accessibility) and apply config scale factor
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
          // Set app icon/logo
          // Note: For actual app icon, update platform-specific files (ios/Runner/Assets.xcassets, android/app/src/main/res, etc.)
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
          themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
          home: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          // Once auth has finished initializing, set initial tab: Learn when logged in, Profile (login) when not
          if (!auth.isInitializing && !_initialTabScheduled) {
            _initialTabScheduled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                setState(() {
                  _currentIndex = auth.isLoggedIn ? 2 : 4; // 2 = Learn, 4 = Profile (login)
                });
              }
            });
          }
          // Sync task notifications to current user so they reappear on login
          if (!auth.isInitializing) {
            Provider.of<TaskNotificationStore>(context, listen: false).setUserId(auth.currentUser?.id);
          }
          // Determine title based on current screen (localized)
          final l10n = AppLocalizations.of(context)!;
          final List<String> screenTitles = [
            l10n.navCreate,
            l10n.navDictionary,
            l10n.navLearn,
            l10n.navTopicIslands,
            l10n.navProfile,
          ];
          final currentTitle = screenTitles[_currentIndex];

          // Create bottom navigation bar
          final bottomNav = NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (int index) {
              setState(() {
                _currentIndex = index;
              });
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

          return Builder(
            builder: (context) {
              // Cache MediaQuery to avoid multiple calls
              final mediaQuery = MediaQuery.of(context);
              final screenWidth = mediaQuery.size.width;
              const breakpoint = 1024.0;
              final isWideScreen = screenWidth >= breakpoint;
              
              if (isWideScreen) {
                // Wide screen layout: centered container with max width 1400px, top bar navigation, no bottom bar
                const maxWidth = 1400.0;
                return Scaffold(
                  key: _wideScreenScaffoldKey,
                  appBar: TopAppBar(
                    title: currentTitle,
                    currentIndex: _currentIndex,
                    onNavigationChanged: (int index) {
                      setState(() {
                        _currentIndex = index;
                      });
                    },
                    showNavigation: true,
                    onLogoPressed: () {
                      _wideScreenScaffoldKey.currentState?.openDrawer();
                    },
                    actions: [
                      NotificationIconButton(
                        onTapItem: (type, payload) => _onNotificationTap(type, payload, context),
                        onTapUserNotification: (item) => _onUserNotificationTap(item, context),
                      ),
                    ],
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
                // Small screen layout: full width, bottom navigation
                return Scaffold(
                  key: _smallScreenScaffoldKey,
                  appBar: TopAppBar(
                    title: currentTitle,
                    showNavigation: false,
                    onLogoPressed: () {
                      _smallScreenScaffoldKey.currentState?.openDrawer();
                    },
                    actions: [
                      NotificationIconButton(
                        onTapItem: (type, payload) => _onNotificationTap(type, payload, context),
                        onTapUserNotification: (item) => _onUserNotificationTap(item, context),
                      ),
                    ],
                  ),
                  drawer: const InfoDrawer(),
                  body: IndexedStack(
                    index: _currentIndex,
                    children: _buildScreens(context, _goToProfileTab, _currentIndex),
                  ),
                  bottomNavigationBar: bottomNav,
                );
              }
            },
          );
        },
      ),
            );
          },
        );
      },
    );
  }
}
