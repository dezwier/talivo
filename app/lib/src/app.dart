import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'features/create/presentation/screens/create_screen.dart';
import 'features/learn/presentation/screens/learn_screen.dart';
import 'features/dictionary/presentation/screens/dictionary_screen.dart';
import 'features/topics/presentation/screens/topics_screen.dart';
import 'features/profile/presentation/screens/profile_screen.dart';
import 'features/community/presentation/screens/community_screen.dart';
import 'features/shared/providers/auth_provider.dart';
import 'common_widgets/top_app_bar.dart';
import 'common_widgets/info_drawer.dart';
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

  List<Widget> _buildScreens() {
    return [
      const GenerateFlashcardsScreen(),
      const DictionaryScreen(),
      const TopicsScreen(),
      const LearnScreen(),
      ProfileScreen(
        key: const ValueKey('profile_screen'),
        isDarkMode: _isDarkMode,
        onDarkModeChanged: _toggleDarkMode,
      ),
      const CommunityScreen(),
    ];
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
          ),
          themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
          home: Selector<AuthProvider, bool>(
        selector: (context, authProvider) => authProvider.isLoggedIn,
        builder: (context, isLoggedIn, _) {
          // Determine title based on current screen
          final List<String> screenTitles = ['Create', 'Dictionary', 'Topic Islands', 'Learn', 'Profile', 'Community'];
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
                icon: Icon(Icons.folder_outlined),
                selectedIcon: Icon(Icons.folder),
                label: 'Topics',
              ),
              NavigationDestination(
                icon: Icon(Icons.school_outlined),
                selectedIcon: Icon(Icons.school),
                label: 'Learn',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profile',
              ),
              NavigationDestination(
                icon: Icon(Icons.people_outline),
                selectedIcon: Icon(Icons.people),
                label: 'Community',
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
                            children: _buildScreens(),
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
                  ),
                  drawer: const InfoDrawer(),
                  body: IndexedStack(
                    index: _currentIndex,
                    children: _buildScreens(),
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
