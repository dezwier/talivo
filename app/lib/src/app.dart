import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'features/create/presentation/screens/create_screen.dart';
import 'features/learn/presentation/screens/learn_screen.dart';
import 'features/dictionary/presentation/screens/dictionary_screen.dart';
import 'features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'features/dictionary/domain/paired_dictionary_item.dart';
import 'features/dictionary/data/dictionary_service.dart';
import 'features/topics/presentation/screens/topics_screen.dart';
import 'features/profile/presentation/screens/profile_screen.dart';
import 'features/shared/providers/auth_provider.dart';
import 'features/shared/providers/task_notification_store.dart';
import 'features/shared/providers/card_processing_store.dart';
import 'features/shared/domain/task_notification.dart';
import 'features/shared/domain/user_notification.dart';
import 'features/shared/data/topic_service.dart';
import 'features/profile/presentation/widgets/topic_drawer.dart';
import 'common_widgets/top_app_bar.dart';
import 'common_widgets/info_drawer.dart';
import 'common_widgets/notification_icon_button.dart';
import 'common_widgets/concept_drawer/concept_drawer.dart';
import 'common_widgets/concept_drawer/concept_delete.dart';
import 'constants/app_colors.dart';
import 'constants/app_typography.dart';

class ArchipelagoApp extends StatefulWidget {
  const ArchipelagoApp({super.key});

  @override
  State<ArchipelagoApp> createState() => _ArchipelagoAppState();
}

class _ArchipelagoAppState extends State<ArchipelagoApp> {
  int _currentIndex = 0;
  bool _isDarkMode = false;
  final GlobalKey<ScaffoldState> _wideScreenScaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<ScaffoldState> _smallScreenScaffoldKey = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    _loadThemePreference();
  }

  List<Widget> _buildScreens(BuildContext scaffoldContext) {
    return [
      const GenerateFlashcardsScreen(),
      const DictionaryScreen(),
      const LearnScreen(),
      const TopicsScreen(),
      ProfileScreen(
        key: const ValueKey('profile_screen'),
        isDarkMode: _isDarkMode,
        onDarkModeChanged: _toggleDarkMode,
      ),
    ];
  }

  Future<void> _handleConceptDrawerEdit(BuildContext scaffoldContext, PairedDictionaryItem? item, void Function()? onEditDoneWithoutRegen) async {
    if (item == null || !scaffoldContext.mounted) return;
    final result = await showDialog<EditResult>(
      context: scaffoldContext,
      builder: (_) => EditConceptScreen(item: item),
    );
    if (result?.success != true || !scaffoldContext.mounted) return;
    if (result!.phraseChanged) {
      if (scaffoldContext.mounted) {
        ScaffoldMessenger.of(scaffoldContext).showSnackBar(
          const SnackBar(
            content: Text('You\'ll be notified when the card is updated.'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
        Navigator.of(scaffoldContext).pop(); // close drawer only after save when phrase changed
      }
      final store = Provider.of<TaskNotificationStore>(scaffoldContext, listen: false);
      final processingStore = Provider.of<CardProcessingStore>(scaffoldContext, listen: false);
      processingStore.addEditInProgress(item.conceptId);
      runPostEditRegenAndAudio(item).then((_) {
        store.addCompleted(
          HeavyTaskType.cardEdited,
          payload: {'conceptId': item.conceptId, 'conceptTerm': item.conceptTerm ?? ''},
        );
      }).whenComplete(() {
        processingStore.removeEditInProgress(item.conceptId);
      });
    } else {
      onEditDoneWithoutRegen?.call();
      if (scaffoldContext.mounted) {
        ScaffoldMessenger.of(scaffoldContext).showSnackBar(
          const SnackBar(
            content: Text('Changes saved.'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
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
        ScaffoldMessenger.of(scaffoldContext).showSnackBar(
          const SnackBar(content: Text('Concept deleted successfully')),
        );
      }
    } catch (e) {
      if (scaffoldContext.mounted) {
        ScaffoldMessenger.of(scaffoldContext).showSnackBar(
          SnackBar(
            content: Text('Failed to delete: $e'),
            backgroundColor: Colors.red,
          ),
        );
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
    final topic = await TopicService.getTopic(item.topicId);
    if (!scaffoldContext.mounted) return;
    if (topic == null) {
      ScaffoldMessenger.of(scaffoldContext).showSnackBar(
        const SnackBar(content: Text('Topic not found')),
      );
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
    return LayoutBuilder(
      builder: (context, constraints) {
        // Get screen width for responsive font scaling
        final screenWidth = constraints.maxWidth;
        final fontScale = AppTypography.getFontScale(screenWidth);

        return MaterialApp(
          title: 'Archipelago',
          debugShowCheckedModeBanner: false,
          builder: (context, child) {
            // Prevent text scaling issues that can cause performance problems
            final mediaQuery = MediaQuery.of(context);
            return MediaQuery(
              data: mediaQuery.copyWith(textScaler: TextScaler.linear(1.0)),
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
          home: Selector<AuthProvider, bool>(
        selector: (context, authProvider) => authProvider.isLoggedIn,
        builder: (context, isLoggedIn, _) {
          // Sync task notifications to current user so they reappear on login
          final auth = Provider.of<AuthProvider>(context, listen: false);
          if (!auth.isInitializing) {
            Provider.of<TaskNotificationStore>(context, listen: false).setUserId(auth.currentUser?.id);
          }
          // Determine title based on current screen
          final List<String> screenTitles = ['Create', 'Dictionary', 'Learn', 'Topic Islands', 'Profile'];
          final currentTitle = screenTitles[_currentIndex];

          // Create bottom navigation bar
          final bottomNav = NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (int index) {
              setState(() {
                _currentIndex = index;
              });
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.edit_outlined),
                selectedIcon: Icon(Icons.edit),
                label: 'Create',
              ),
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book),
                label: 'Dictionary',
              ),
              NavigationDestination(
                icon: Icon(Icons.school_outlined),
                selectedIcon: Icon(Icons.school),
                label: 'Learn',
              ),
              NavigationDestination(
                icon: Icon(Icons.folder_special_outlined),
                selectedIcon: Icon(Icons.folder_special),
                label: 'Topic Islands',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profile',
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
                              children: _buildScreens(context),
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
                    children: _buildScreens(context),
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
  }
}
