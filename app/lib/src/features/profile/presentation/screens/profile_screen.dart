import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/task_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/profile/presentation/controllers/profile_controller.dart';
import 'package:archipelago/src/features/profile/data/oauth_sign_in_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/auth/auth_view.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_header_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercises_daily_chart_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/account_settings_sheet.dart';
import 'package:archipelago/src/features/community/presentation/widgets/language_learners_tab.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/app_colors.dart';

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
      if (mounted) {
        final user = Provider.of<AuthProvider>(context, listen: false).currentUser;
        Provider.of<UserNotificationStore>(context, listen: false).refresh();
        if (user != null) {
          Provider.of<TaskNotificationStore>(context, listen: false).setUserId(user.id);
        }
      }
    } else {
      _showError(result['message'] as String);
    }
  }

  Future<void> _handleSignInWithGoogle({bool forceAccountPicker = true}) async {
    setState(() => _isLoading = true);
    try {
      final result = await OAuthSignInService.signInWithGoogle(forceAccountPicker: forceAccountPicker);
      if (result == null) {
        setState(() => _isLoading = false);
        if (mounted && kIsWeb) {
          _showError(
            'Google sign-in was cancelled or failed. On web: add the exact URL from your address bar (e.g. http://localhost:PORT) to Authorized JavaScript origins for your Web client in Google Cloud Console. Open the browser console (F12 → Console) for the real error.',
          );
        }
        return;
      }
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final loginResult = await authProvider.loginWithGoogle(result.idToken);
      setState(() => _isLoading = false);
      if (loginResult['success'] == true) {
        _showSuccess(loginResult['message'] as String);
        if (mounted) {
          final user = Provider.of<AuthProvider>(context, listen: false).currentUser;
          Provider.of<UserNotificationStore>(context, listen: false).refresh();
          if (user != null) {
            Provider.of<TaskNotificationStore>(context, listen: false).setUserId(user.id);
          }
        }
      } else {
        final code = loginResult['code'] as String?;
        final message = loginResult['message'] as String? ?? '';
        if (code == 'google_account_not_linked' && mounted) {
          await _showGoogleAccountNotLinkedDialog(message);
        } else {
          _showError(message);
        }
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showError('Google sign-in failed: ${e.toString()}');
    }
  }

  Future<void> _showGoogleAccountNotLinkedDialog(String message) async {
    if (!mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Google account not linked'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('password'),
            child: const Text('Sign in with password'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('retry'),
            child: const Text('Choose another Google account'),
          ),
        ],
      ),
    );
    if (choice == 'retry' && mounted) {
      await _handleSignInWithGoogle(forceAccountPicker: true);
    }
  }

  Future<void> _handleSignInWithApple() async {
    setState(() => _isLoading = true);
    try {
      final result = await OAuthSignInService.signInWithApple();
      if (result == null) {
        setState(() => _isLoading = false);
        return;
      }
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final loginResult = await authProvider.loginWithApple(
        idToken: result.idToken,
        email: result.email,
        fullName: result.fullName,
      );
      setState(() => _isLoading = false);
      if (loginResult['success'] == true) {
        _showSuccess(loginResult['message'] as String);
        if (mounted) {
          final user = Provider.of<AuthProvider>(context, listen: false).currentUser;
          Provider.of<UserNotificationStore>(context, listen: false).refresh();
          if (user != null) {
            Provider.of<TaskNotificationStore>(context, listen: false).setUserId(user.id);
          }
        }
      } else {
        final code = loginResult['code'] as String?;
        final message = loginResult['message'] as String? ?? '';
        if (code == 'apple_account_not_linked' && mounted) {
          await _showAppleAccountNotLinkedDialog(message);
        } else {
          _showError(message);
        }
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showError('Apple sign-in failed: ${e.toString()}');
    }
  }

  Future<void> _showAppleAccountNotLinkedDialog(String message) async {
    if (!mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apple account not linked'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('password'),
            child: const Text('Sign in with password'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('retry'),
            child: const Text('Use a different Apple ID'),
          ),
        ],
      ),
    );
    if (choice == 'retry' && mounted) {
      await _handleSignInWithApple();
    }
  }

  void _showError(String message) {
    AppSnackbar.showError(context, message);
  }

  void _showSuccess(String message) {
    AppSnackbar.showSuccess(context, message);
  }

  Future<void> _handleRegister(
    String username,
    String email,
    String password,
    String nativeLanguage,
    String? learningLanguage,
  ) async {
    if (username.isEmpty || email.isEmpty || password.isEmpty) {
      _showError('Please fill in all fields');
      return;
    }
    if (password.length < 6) {
      _showError('Password must be at least 6 characters');
      return;
    }
    setState(() => _isLoading = true);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.register(
      username,
      email,
      password,
      nativeLanguage,
      learningLanguage,
    );
    setState(() => _isLoading = false);
    if (result['success'] == true) {
      _showSuccess(result['message'] as String);
    } else {
      _showError(result['message'] as String);
    }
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
      builder: (context) => DraggableSheetWrapper(
        childBuilder: (scrollController) => AccountSettingsSheet(
          currentUser: currentUser,
          isDarkMode: widget.isDarkMode,
          onDarkModeChanged: widget.onDarkModeChanged,
          scrollController: scrollController,
        ),
      ),
    );
  }

  Future<void> _handleLogout() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    await authProvider.logout();
    if (mounted) {
      Provider.of<UserNotificationStore>(context, listen: false).clear();
      Provider.of<TaskNotificationStore>(context, listen: false).setUserId(null);
    }
  }

  void _showLeaderboardsDrawer() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (context) => DraggableSheetWrapper(
        childBuilder: (scrollController) => Container(
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Text(
                      AppLocalizations.of(context)!.profileLeaderboards,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: LanguageLearnersTab(scrollController: scrollController),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileActionRow(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    final textStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w500,
        );
    return Row(
      children: [
        Expanded(
          child: TextButton.icon(
            onPressed: _showAccountSettings,
            icon: Icon(Icons.settings_outlined, size: 18, color: color),
            label: Text(AppLocalizations.of(context)!.settingsTitle, style: textStyle),
            style: TextButton.styleFrom(
              foregroundColor: color,
              padding: const EdgeInsets.symmetric(vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: _showLeaderboardsDrawer,
            icon: Icon(Icons.leaderboard_outlined, size: 18, color: color),
            label: Text(AppLocalizations.of(context)!.profileLeaderboards, style: textStyle),
            style: TextButton.styleFrom(
              foregroundColor: color,
              padding: const EdgeInsets.symmetric(vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: _handleLogout,
            icon: Icon(Icons.logout, size: 18, color: color),
            label: Text(AppLocalizations.of(context)!.profileLogout, style: textStyle),
            style: TextButton.styleFrom(
              foregroundColor: color,
              padding: const EdgeInsets.symmetric(vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
      ],
    );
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
                      ScreenHeader(
                        title: AppLocalizations.of(context)!.navProfile,
                        description: AppLocalizations.of(context)!.profileScreenDescription,
                        icon: Icons.person_rounded,
                      ),
                      const SizedBox(height: 16),
                      if (isWideScreen) ...[
                        // Wide screen: 3 buttons full width, then Row so summary and calendar align at top
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildProfileActionRow(context),
                              const SizedBox(height: 12),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                          horizontalMargin: 0,
                                          showSettingsButton: false,
                                          showLogoutButton: false,
                                        ),
                                        const SizedBox(height: 16),
                                        RepaintBoundary(
                                          child: ExercisesDailyChartCard(
                                            key: const ValueKey('practice-daily-time'),
                                            practiceDaily: _controller.practiceDaily,
                                            languages: _controller.languages,
                                            horizontalMargin: 0,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: RepaintBoundary(
                                      child: ExerciseCalendarCard(
                                        key: ValueKey('calendar-${_controller.practiceDaily?.languageData.length ?? 0}'),
                                        userId: currentUser.id,
                                        maxBins: 20,
                                        userCreatedAt: currentUser.createdAt,
                                        dailyGoal: currentUser.dailyGoal,
                                        maxMonthsPerRow: 6,
                                        horizontalMargin: 0,
                                        showDailyGoalSelector: false,
                                        practiceDaily: _controller.practiceDaily,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ]
                      else
                        // Small screen: 3 buttons then summary and day chart stacked
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16.0),
                              child: _buildProfileActionRow(context),
                            ),
                            const SizedBox(height: 12),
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
                              showSettingsButton: false,
                              showLogoutButton: false,
                            ),
                            const SizedBox(height: 16),
                            RepaintBoundary(
                              child: ExercisesDailyChartCard(
                                key: const ValueKey('practice-daily-time'),
                                practiceDaily: _controller.practiceDaily,
                                languages: _controller.languages,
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
                            maxBins: 20, // Effective max for filter UI (Fibonacci has no cap)
                            userCreatedAt: currentUser.createdAt,
                            dailyGoal: currentUser.dailyGoal,
                            showDailyGoalSelector: false,
                            practiceDaily: _controller.practiceDaily,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16), // Bottom margin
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
      onSignInWithGoogle: _handleSignInWithGoogle,
      onSignInWithApple: _handleSignInWithApple,
      onRegister: _handleRegister,
      onShowError: _showError,
    );
  }
}

