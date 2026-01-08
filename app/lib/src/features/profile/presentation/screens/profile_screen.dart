import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/profile/presentation/controllers/profile_controller.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/auth/auth_view.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_header_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercises_daily_chart_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/account_settings_sheet.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_island_card.dart';

class ProfileScreen extends StatefulWidget {
  final bool isDarkMode;
  final Function(bool) onDarkModeChanged;

  const ProfileScreen({
    super.key,
    required this.isDarkMode,
    required this.onDarkModeChanged,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final ProfileController _controller;
  
  // Login form controllers
  final _loginUsernameController = TextEditingController();
  final _loginPasswordController = TextEditingController();
  bool _isLoading = false;
  

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    
    _controller = ProfileController(authProvider, topicsProvider, languagesProvider);
    
    // Listen to lesson completion events to refresh statistics (which updates both charts)
    LessonCompletionNotifier().addListener(_onLessonCompleted);
  }

  @override
  void dispose() {
    LessonCompletionNotifier().removeListener(_onLessonCompleted);
    _controller.dispose();
    _loginUsernameController.dispose();
    _loginPasswordController.dispose();
    super.dispose();
  }

  void _onLessonCompleted() {
    // Refresh statistics when a lesson is completed
    // This updates both the daily chart and the calendar chart
    _controller.loadStatistics(isRefresh: true);
  }

  Future<void> _handleLogin() async {
    final username = _loginUsernameController.text.trim();
    final password = _loginPasswordController.text;

    if (username.isEmpty || password.isEmpty) {
      _showError('Please fill in all fields');
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.login(username, password);

    setState(() {
      _isLoading = false;
    });

    if (result['success'] == true) {
      _showSuccess(result['message'] as String);
    } else {
      _showError(result['message'] as String);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<void> _handleImageUpload() async {
    final result = await _controller.pickProfileImage();
    if (result['success'] == true) {
      _showSuccess(result['message'] as String? ?? 'Profile image uploaded successfully');
    } else {
      _showError(result['message'] as String? ?? 'Failed to upload profile image');
    }
  }

  void _showAccountSettings() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    if (currentUser == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (context) => AccountSettingsSheet(
        currentUser: currentUser,
        isDarkMode: widget.isDarkMode,
        onDarkModeChanged: widget.onDarkModeChanged,
      ),
    );
  }

  Future<void> _handleLogout() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    await authProvider.logout();
  }


  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        // Show loading while initializing
        if (authProvider.isInitializing) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        // If user is logged in, show profile
        if (authProvider.isLoggedIn) {
          return _buildProfileView(authProvider);
        }

        // Otherwise show login/register
        return _buildAuthView();
      },
    );
  }

  Widget _buildProfileView(AuthProvider authProvider) {
    final currentUser = authProvider.currentUser;
    if (currentUser == null) return _buildAuthView();
    
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return Scaffold(
          body: RefreshIndicator(
            onRefresh: _controller.refreshProfile,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWideScreen = constraints.maxWidth >= 1024;
                
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const ScreenHeader(
                        title: 'Profile',
                        description: 'Track your learning progress and statistics. View your daily practice, calendar, and manage your account settings.',
                        icon: Icons.person_rounded,
                      ),
                      const SizedBox(height: 16),
                      if (isWideScreen) ...[
                        // Wide screen: Summary and topic islands side by side
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: ProfileHeaderCard(
                                    currentUser: currentUser,
                                    summaryStats: _controller.summaryStats,
                                    statsError: _controller.statsError,
                                    isRefreshingStats: _controller.isRefreshingStats,
                                    isUploadingImage: _controller.isUploadingImage,
                                    onImageTap: _handleImageUpload,
                                    onRetryStats: () => _controller.loadStatistics(),
                                    onSettingsTap: _showAccountSettings,
                                    onLogoutTap: _handleLogout,
                                    horizontalMargin: 0,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: TopicIslandCard(
                                    topics: _controller.topics,
                                    currentUser: currentUser,
                                    isLoading: _controller.isLoadingTopics,
                                    horizontalMargin: 0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Wide screen: Day chart and calendar side by side (50% each)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: RepaintBoundary(
                                  child: ExercisesDailyChartCard(
                                    key: ValueKey('practice-daily-${_controller.practiceMetricType}-${_controller.isCumulative}'),
                                    practiceDaily: _controller.practiceDaily,
                                    languages: _controller.languages,
                                    initialMetricType: _controller.practiceMetricType,
                                    onMetricTypeChanged: _controller.setPracticeMetricType,
                                    isCumulative: _controller.isCumulative,
                                    onCumulativeChanged: _controller.setCumulative,
                                    horizontalMargin: 0,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: RepaintBoundary(
                                  child: ExerciseCalendarCard(
                                    key: ValueKey('calendar-${_controller.practiceDaily?.languageData.length ?? 0}'),
                                    userId: currentUser.id,
                                    filterState: _controller.filterState,
                                    maxBins: currentUser.leitnerMaxBins,
                                    userCreatedAt: currentUser.createdAt,
                                    dailyGoal: currentUser.dailyGoal,
                                    maxMonthsPerRow: 6,
                                    horizontalMargin: 0,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ]
                      else
                        // Small screen: Summary and day chart stacked
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ProfileHeaderCard(
                              currentUser: currentUser,
                              summaryStats: _controller.summaryStats,
                              statsError: _controller.statsError,
                              isRefreshingStats: _controller.isRefreshingStats,
                              isUploadingImage: _controller.isUploadingImage,
                              onImageTap: _handleImageUpload,
                              onRetryStats: () => _controller.loadStatistics(),
                              onSettingsTap: _showAccountSettings,
                              onLogoutTap: _handleLogout,
                            ),
                            const SizedBox(height: 16),
                            TopicIslandCard(
                              topics: _controller.topics,
                              currentUser: currentUser,
                              isLoading: _controller.isLoadingTopics,
                            ),
                            const SizedBox(height: 16),
                            RepaintBoundary(
                              child: ExercisesDailyChartCard(
                                key: ValueKey('practice-daily-${_controller.practiceMetricType}-${_controller.isCumulative}'),
                                practiceDaily: _controller.practiceDaily,
                                languages: _controller.languages,
                                initialMetricType: _controller.practiceMetricType,
                                onMetricTypeChanged: _controller.setPracticeMetricType,
                                isCumulative: _controller.isCumulative,
                                onCumulativeChanged: _controller.setCumulative,
                              ),
                            ),
                          ],
                        ),
                      // Calendar - full width for small screens, responsive months per row
                      if (!isWideScreen) ...[
                        const SizedBox(height: 16),
                        RepaintBoundary(
                          child: ExerciseCalendarCard(
                            key: ValueKey('calendar-${_controller.practiceDaily?.languageData.length ?? 0}'),
                            userId: currentUser.id,
                            filterState: _controller.filterState,
                            maxBins: currentUser.leitnerMaxBins,
                            userCreatedAt: currentUser.createdAt,
                            dailyGoal: currentUser.dailyGoal,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildAuthView() {
    return AuthView(
      usernameController: _loginUsernameController,
      passwordController: _loginPasswordController,
      isLoading: _isLoading,
      onLogin: _handleLogin,
    );
  }
}

