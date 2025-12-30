import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/profile/presentation/controllers/profile_controller.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/auth/auth_view.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_header_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercises_daily_chart_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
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
  }

  @override
  void dispose() {
    _controller.dispose();
    _loginUsernameController.dispose();
    _loginPasswordController.dispose();
    super.dispose();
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

  void _fillTestLoginData(int userNumber) {
    final testUsers = [
      {'username': 'dezwier', 'password': 'password123'},
      {'username': 'testuser2', 'password': 'password123'},
      {'username': 'testuser3', 'password': 'password123'},
    ];

    if (userNumber >= 1 && userNumber <= 3) {
      final user = testUsers[userNumber - 1];
      // Use value setter which is more explicit and persists across rebuilds (same as register screen)
      final username = user['username']!;
      final password = user['password']!;
      _loginUsernameController.value = TextEditingValue(
        text: username,
        selection: TextSelection.collapsed(offset: username.length),
      );
      _loginPasswordController.value = TextEditingValue(
        text: password,
        selection: TextSelection.collapsed(offset: password.length),
      );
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
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 16),
                  ProfileHeaderCard(
                    currentUser: currentUser,
                    summaryStats: _controller.summaryStats,
                    statsError: _controller.statsError,
                    isRefreshingStats: _controller.isRefreshingStats,
                    isUploadingImage: _controller.isUploadingImage,
                    onImageTap: _handleImageUpload,
                    onRetryStats: () => _controller.loadStatistics(),
                  ),
                  const SizedBox(height: 16),
                  // Statistics cards
                  ExercisesDailyChartCard(
                    key: ValueKey('practice-daily-${_controller.practiceMetricType}'),
                    practiceDaily: _controller.practiceDaily,
                    languages: _controller.languages,
                    initialMetricType: _controller.practiceMetricType,
                    onMetricTypeChanged: _controller.setPracticeMetricType,
                  ),
                  const SizedBox(height: 16),
                  ExerciseCalendarCard(
                    userId: currentUser.id,
                    filterState: _controller.filterState,
                    maxBins: currentUser.leitnerMaxBins,
                    userCreatedAt: currentUser.createdAt,
                    dailyGoal: currentUser.dailyGoal,
                  ),
                ],
              ),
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
      onFillTestUser1: () => _fillTestLoginData(1),
      onFillTestUser2: () => _fillTestLoginData(2),
      onFillTestUser3: () => _fillTestLoginData(3),
    );
  }
}

