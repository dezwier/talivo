import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/language_activity_provider.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/profile/presentation/controllers/profile_controller.dart';
import 'package:archipelago/src/features/profile/data/oauth_sign_in_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/auth/oauth_web_stub.dart'
    if (dart.library.html) 'package:archipelago/src/features/profile/presentation/widgets/auth/oauth_web_impl.dart'
    as oauth_web;
import 'package:archipelago/src/features/profile/presentation/widgets/auth/auth_view.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/user_profile_content.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_loading_content.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/account_settings_sheet.dart';
import 'package:archipelago/src/features/community/presentation/widgets/language_learners_tab.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/core/logging/startup_trace.dart';

class ProfileScreen extends StatefulWidget {
  /// When false, initial stats load is deferred until the tab is first shown (reduces API calls on app start).
  final bool isCurrentTab;
  final bool forceInitialLoad;
  final ThemeMode themeMode;
  final void Function(ThemeMode) onThemeModeChanged;

  const ProfileScreen({
    super.key,
    this.isCurrentTab = true,
    this.forceInitialLoad = false,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  State<ProfileScreen> createState() => ProfileScreenState();
}

class ProfileScreenState extends State<ProfileScreen> {
  late final ValueNotifier<bool> _isProfileCurrentTabNotifier;
  late final ProfileController _controller;
  late final LessonCompletionNotifier _lessonCompletionNotifier;

  // Login form controllers
  final _loginUsernameController = TextEditingController();
  final _loginPasswordController = TextEditingController();
  bool _isLoading = false;
  final GlobalKey<AuthViewState> _authViewKey = GlobalKey<AuthViewState>();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _isProfileCurrentTabNotifier = ValueNotifier(false);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);

    _controller = ProfileController(authProvider, topicsProvider,
        languagesProvider, _isProfileCurrentTabNotifier);
    _lessonCompletionNotifier =
        Provider.of<LessonCompletionNotifier>(context, listen: false);

    if (kIsWeb) {
      oauth_web.warmUpGoogleSignInWeb();
    }

    // Listen to lesson completion events to refresh statistics (which updates the calendar)
    _lessonCompletionNotifier.addListener(_onLessonCompleted);
  }

  @override
  void dispose() {
    _lessonCompletionNotifier.removeListener(_onLessonCompleted);
    _isProfileCurrentTabNotifier.dispose();
    _controller.dispose();
    _loginUsernameController.dispose();
    _loginPasswordController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Returns the profile list to the top; no-op while logged out.
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  void _onLessonCompleted() {
    // Learn owns Leitner. Skip Profile calendar/summary until this tab is shown.
    if (!widget.isCurrentTab) {
      _controller.markStatisticsStale();
      return;
    }
    _controller.loadStatistics(isRefresh: true, loadLeitner: false);
  }

  Future<bool> _deleteLanguageProgress(String languageCode) async {
    final result = await _controller.deleteLanguageProgress(languageCode);
    if (!mounted) return false;
    if (result['success'] == true) {
      await Provider.of<LanguageActivityProvider>(context, listen: false)
          .refresh();
      if (!mounted) return true;
      unawaited(
        Provider.of<CefrProgressProvider>(context, listen: false).refresh(),
      );
      return true;
    }
    return false;
  }

  Future<void> _hydrateAndRefreshNotifications() async {
    if (!mounted) return;
    final uid =
        Provider.of<AuthProvider>(context, listen: false).currentUser?.id;
    if (uid == null) return;
    final store = Provider.of<UserNotificationStore>(context, listen: false);
    await store.hydrate(uid);
    store.refreshInBackground(authenticatedUserId: uid);
  }

  static String _googleSignInErrorMessage(bool hasClientId) {
    if (hasClientId) {
      return 'Google sign-in failed (no token from Google). '
          'Run with ./run from the app directory. On Android: run "flutter clean" then "./run --release" so the server client ID is applied; and add your SHA-1 to the Android OAuth client in Google Cloud Console.';
    }
    return 'Google sign-in failed: app was built without GOOGLE_WEB_CLIENT_ID. '
        'Stop the app, then from terminal run: cd app; ./run -d DEVICE_ID (flutter devices for ID). '
        'Do not start the app from the IDE Run button.';
  }

  Future<void> _handleLogin() async {
    final email = _loginUsernameController.text.trim();
    final password = _loginPasswordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showError('Please fill in all fields');
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.login(email, password);

    setState(() {
      _isLoading = false;
    });

    if (result['success'] == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Future.delayed(const Duration(milliseconds: 600), () async {
          if (!mounted) return;
          await _hydrateAndRefreshNotifications();
        });
      });
    } else {
      _showError(result['message'] as String? ?? 'Something went wrong.');
    }
  }

  /// Shared success/error handling for Google sign-in (used by both button flow and web GIS flow).
  Future<void> _handleSignInWithGoogleWithToken(
    String idToken, {
    String? accessToken,
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    setState(() => _isLoading = true);
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final loginResult = await authProvider.loginWithGoogle(
        idToken,
        accessToken: accessToken,
        nativeLanguage: nativeLanguage,
        learningLanguage: learningLanguage,
        loginOnly: loginOnly,
      );
      if (loginResult['success'] == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _isLoading = false);
          Future.delayed(const Duration(milliseconds: 600), () async {
            if (!mounted) return;
            await _hydrateAndRefreshNotifications();
          });
        });
      } else {
        setState(() => _isLoading = false);
        final code = loginResult['code'] as String?;
        final message = loginResult['message'] as String? ?? '';
        if (code == 'account_not_found' && mounted) {
          await _showAccountNotFoundGoToSignUpDialog();
        } else if (code == 'google_account_not_linked' && mounted) {
          await _showGoogleAccountNotLinkedDialog(message);
        } else {
          // Includes provider_disconnected (unlinked Google/Apple) and other errors
          _showError(message);
        }
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showError('Google sign-in failed: ${e.toString()}');
    }
  }

  Future<void> _handleSignInWithGoogle({
    bool forceAccountPicker = true,
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    if (kIsWeb) {
      // Web uses GIS button + authenticationEvents; this path is only for mobile.
      return;
    }
    setState(() => _isLoading = true);
    try {
      final result = await OAuthSignInService.signInWithGoogle(
          forceAccountPicker: forceAccountPicker);
      if (result == null) {
        setState(() => _isLoading = false);
        if (OAuthSignInService.consumeLastGoogleSignInWasCancelled()) {
          return;
        }
        if (mounted) {
          final hasClientId = OAuthSignInService.hasServerClientId;
          _showError(_googleSignInErrorMessage(hasClientId));
        }
        return;
      }
      await _handleSignInWithGoogleWithToken(
        result.idToken,
        accessToken: result.accessToken,
        nativeLanguage: nativeLanguage,
        learningLanguage: learningLanguage,
        loginOnly: loginOnly,
      );
    } catch (e) {
      setState(() => _isLoading = false);
      if (OAuthSignInService.consumeLastGoogleSignInWasCancelled()) {
        return;
      }
      _showError('Google sign-in failed. Try again or use email sign-in.');
    }
  }

  Future<void> _showAccountNotFoundGoToSignUpDialog() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(ctx)!.authSignUp),
        content: Text(AppLocalizations.of(ctx)!.authAccountNotFoundGoToSignUp),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _authViewKey.currentState?.switchToSignUpTab();
            },
            child: Text(AppLocalizations.of(ctx)!.authGoToSignUpButton),
          ),
        ],
      ),
    );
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

  Future<void> _handleSignInWithApple({
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    setState(() => _isLoading = true);
    try {
      final result = await OAuthSignInService.signInWithApple();
      if (result == null) {
        setState(() => _isLoading = false);
        return;
      }
      if (!mounted) return;
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final loginResult = await authProvider.loginWithApple(
        idToken: result.idToken,
        rawNonce: result.rawNonce,
        authorizationCode: result.authorizationCode,
        nativeLanguage: nativeLanguage,
        learningLanguage: learningLanguage,
        loginOnly: loginOnly,
      );
      if (loginResult['success'] == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _isLoading = false);
          Future.delayed(const Duration(milliseconds: 600), () async {
            if (!mounted) return;
            await _hydrateAndRefreshNotifications();
          });
        });
      } else {
        setState(() => _isLoading = false);
        final code = loginResult['code'] as String?;
        final message = loginResult['message'] as String? ?? '';
        if (code == 'account_not_found' && mounted) {
          await _showAccountNotFoundGoToSignUpDialog();
        } else if (code == 'apple_account_not_linked' && mounted) {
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
    );
    setState(() => _isLoading = false);
    if (result['success'] != true) {
      _showError(result['message'] as String? ?? 'Registration failed.');
    }
  }

  Future<void> _showAccountSettings() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    if (currentUser == null) return;

    final action = await showModalBottomSheet<AccountSettingsResult?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (context) => DraggableSheetWrapper(
        childBuilder: (scrollController) => AccountSettingsSheet(
          currentUser: currentUser,
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
          scrollController: scrollController,
        ),
      ),
    );

    if (action == null || !mounted) return;
    final l10n = AppLocalizations.of(context)!;
    if (action == AccountSettingsResult.deleteAccount) {
      final result = await authProvider.deleteAccount();
      if (!mounted) return;
      if (result['success'] == true) {
        AppSnackbar.showSuccess(context, l10n.settingsDeleteAccountSuccess);
      } else {
        AppSnackbar.showError(context,
            result['message'] as String? ?? l10n.settingsDeleteAccountFailed);
      }
    } else {
      assert(action == AccountSettingsResult.deleteAllData);
      final result = await authProvider.deleteAllDataKeepAccount();
      if (!mounted) return;
      if (result['success'] == true) {
        AppSnackbar.showSuccess(context, l10n.settingsDeleteAllDataSuccess);
      } else {
        AppSnackbar.showError(context,
            result['message'] as String? ?? l10n.settingsDeleteAllDataFailed);
      }
    }
  }

  Future<void> _handleLogout() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    await authProvider.logout();
    if (mounted) {
      Provider.of<UserNotificationStore>(context, listen: false).clear();
    }
  }

  void _onCommunityPressed() {
    _showCommunityDrawer();
  }

  void _showCommunityDrawer() {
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
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
                child: Row(
                  children: [
                    Text(
                      AppLocalizations.of(context)!.profileCommunity,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: CommunityDrawerTab(
                  scrollController: scrollController,
                  onOpenPremiumDrawer: () =>
                      showPremiumComparisonDrawer(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileActionRow(BuildContext context) {
    final color =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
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
            label: Text(AppLocalizations.of(context)!.settingsTitle,
                style: textStyle),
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
            onPressed: _onCommunityPressed,
            icon: Icon(Icons.groups_outlined, size: 18, color: color),
            label: Text(AppLocalizations.of(context)!.profileCommunity,
                style: textStyle),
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
            label: Text(AppLocalizations.of(context)!.profileLogout,
                style: textStyle),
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
    _isProfileCurrentTabNotifier.value = widget.isCurrentTab;
    if (widget.isCurrentTab) {
      StartupTrace.mark('profile_tab_visible');
    }
    if (widget.isCurrentTab || widget.forceInitialLoad) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _controller.startInitialLoadIfNeeded();
        _controller.reloadStatisticsIfStale();
        unawaited(
          Provider.of<CefrProgressProvider>(context, listen: false).load(),
        );
      });
    }
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        // Show loading while initializing
        if (authProvider.isInitializing) {
          return const Scaffold(body: ProfileLoadingContent());
        }

        // If user is logged in, show profile
        if (authProvider.isLoggedIn) {
          if (widget.isCurrentTab) {
            StartupTrace.mark('profile_first_interactive');
          }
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

    final cefrProgressProvider = context.watch<CefrProgressProvider>();
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return Scaffold(
          body: AppRefreshIndicator(
            onRefresh: () async {
              await Future.wait([
                _controller.refreshProfile(),
                cefrProgressProvider.refresh(),
              ]);
            },
            child: ListView(
              key: const ValueKey<String>('profile-list'),
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ScreenHeader(
                      title: AppLocalizations.of(context)!.navProfile,
                      description: AppLocalizations.of(context)!
                          .profileScreenDescription,
                      icon: Icons.person_rounded,
                    ),
                    const SizedBox(height: 16),
                    // 3 buttons then shared profile content (header + trophies + calendar)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildProfileActionRow(context),
                          const SizedBox(height: 12),
                          RepaintBoundary(
                            child: UserProfileContent(
                              user: currentUser,
                              currentUser: currentUser,
                              summaryStats: _controller.summaryStats,
                              statsError: _controller.statsError,
                              isRefreshingStats: _controller.isRefreshingStats,
                              isUploadingImage: false,
                              onImageTap:
                                  () {}, // Replace image only in Settings → Profile tab
                              onRetryStats: () => _controller.loadStatistics(),
                              onSettingsTap: _showAccountSettings,
                              onLogoutTap: _handleLogout,
                              showSettingsButton: false,
                              showLogoutButton: false,
                              isReadOnly: false,
                              horizontalMargin: 0,
                              trophies: _controller.trophies,
                              isLoadingTrophies: _controller.isLoadingTrophies,
                              practiceDaily: _controller.practiceDaily,
                              usePublicEndpoint: false,
                              filterState: _controller.filterState,
                              onDeleteLanguageProgress: _deleteLanguageProgress,
                              cefrProgress: cefrProgressProvider.progress,
                              isLoadingCefrProgress:
                                  cefrProgressProvider.isLoading,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16), // Bottom margin
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleForgotPassword() async {
    final emailController =
        TextEditingController(text: _loginUsernameController.text.trim());
    if (!mounted) return;
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(AppLocalizations.of(ctx)!.authForgotPasswordDialogTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(AppLocalizations.of(ctx)!.authForgotPasswordDialogMessage),
              const SizedBox(height: 16),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(ctx)!.authEmailLabel,
                  hintText: AppLocalizations.of(ctx)!.authEmailHint,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(AppLocalizations.of(ctx)!.authSendResetLink),
            ),
          ],
        );
      },
    );
    if (submitted != true || !mounted) return;
    final email = emailController.text.trim();
    if (email.isEmpty) {
      _showError(AppLocalizations.of(context)!.authValidEmail);
      return;
    }
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.sendPasswordResetEmail(email);
    if (!mounted) return;
    if (result['success'] == true) {
      _showSuccess(AppLocalizations.of(context)!.authResetEmailSent);
    } else {
      _showError(result['message'] as String? ?? 'Failed to send reset email.');
    }
  }

  Widget _buildAuthView() {
    final googleSignInButton = oauth_web
        .getGoogleSignInButtonWidget(OAuthSignInService.googleSignInForWeb);
    return AuthView(
      key: _authViewKey,
      usernameController: _loginUsernameController,
      passwordController: _loginPasswordController,
      isLoading: _isLoading,
      onLogin: _handleLogin,
      onForgotPassword: _handleForgotPassword,
      onSignInWithGoogle: _handleSignInWithGoogle,
      onSignInWithApple: _handleSignInWithApple,
      googleSignInButton: googleSignInButton,
      onWebGoogleSignInWithToken: _handleSignInWithGoogleWithToken,
      onRegister: _handleRegister,
      onShowError: _showError,
    );
  }
}
