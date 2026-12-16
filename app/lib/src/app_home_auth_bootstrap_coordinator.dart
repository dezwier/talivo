part of 'app_home.dart';

extension _AppHomeAuthBootstrapCoordinator on _TalivoAppHomeState {
  void _scheduleInitialTabIfNeeded(AuthProvider auth) {
    if (auth.isInitializing || _initialTabScheduled) return;
    _initialTabScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _mutateHomeState(() => _currentIndex =
            auth.isLoggedIn ? AppHomeTabIndex.learn : AppHomeTabIndex.profile);
      }
    });
  }

  void _markSplashReadyWhenLoggedOut(AuthProvider auth) {
    if (auth.isInitializing ||
        auth.isLoggedIn ||
        _didSetSplashReadyForLoggedOut) {
      return;
    }
    _didSetSplashReadyForLoggedOut = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Provider.of<SplashHoldProvider>(context, listen: false)
            .setInitialPageReady(true);
      }
    });
  }

  void _markSplashReadyWhenLoggedIn(AuthProvider auth) {
    if (auth.isInitializing ||
        !auth.isLoggedIn ||
        _didSetSplashReadyForLoggedIn) {
      return;
    }
    _didSetSplashReadyForLoggedIn = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Provider.of<SplashHoldProvider>(context, listen: false)
            .setInitialPageReady(true);
      }
    });
  }

  void _syncLoginLogoutTransitions(AuthProvider auth) {
    final currentUserId = auth.currentUser?.id;
    final previousKey = _previousUserKeyForStartup;
    final currentKey = auth.userDataKey;
    if (previousKey == null && currentKey != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _startStartupLoadingCycle();
      });
    }
    // Logout, another account or deleted data: the app-wide per-user stores
    // start over (after this frame; this runs during build).
    if (previousKey != null && previousKey != currentKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Provider.of<CardProcessingStore>(context, listen: false).reset();
        Provider.of<UserNotificationStore>(context, listen: false).clear();
        FlashcardExportsController.instance.clear();
      });
    }
    _previousUserKeyForStartup = currentKey;

    if (_previousUserIdForLogout != null && currentUserId == null) {
      _previousUserIdForLogout = null;
      _previousUserKeyForStartup = null;
      _didRefreshNotificationsOnColdStart = false;
      _forceInitialProfileLoad = false;
      _forceInitialLearnLoad = false;
      _startupPreloadPhase = _StartupPreloadPhase.idle;
      _didSetSplashReadyForLoggedOut = false;
      _didSetSplashReadyForLoggedIn = false;
      _wasNeedsLanguageSetup = false;
      _languageGateIsFirstSetup = false;
      _removeAppTourOverlay();
      _clearStartupPreloadTimers();
      _currentIndex = AppHomeTabIndex.profile;
      Provider.of<SplashHoldProvider>(context, listen: false).reset();
    } else if (currentUserId != null) {
      _previousUserIdForLogout = currentUserId;
      // Reset so the next logout can immediately mark splash ready again.
      _didSetSplashReadyForLoggedOut = false;
    }
  }

  void _refreshNotificationsOnColdStartIfNeeded(AuthProvider auth) {
    if (auth.isInitializing ||
        !auth.isLoggedIn ||
        _didRefreshNotificationsOnColdStart) {
      return;
    }
    _didRefreshNotificationsOnColdStart = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final authNow = Provider.of<AuthProvider>(context, listen: false);
      final uid = authNow.currentUser?.id;
      if (uid == null) return;
      final store = Provider.of<UserNotificationStore>(context, listen: false);
      Future.microtask(() async {
        await store.hydrate(uid);
        store.refreshInBackground(authenticatedUserId: uid);
      });
    });
  }

  bool _syncLanguageGateSplash(
      AuthProvider auth, LanguagesProvider languagesProvider) {
    final user = auth.currentUser;
    final languagesUnavailable = user != null &&
        languagesProvider.isInitialized &&
        languagesProvider.languages.isNotEmpty &&
        !userLanguagesAreEnabled(
          user: user,
          enabledLanguages: languagesProvider.languages,
        );
    final needsLanguageSetup = !auth.isInitializing &&
        auth.isLoggedIn &&
        user != null &&
        (user.needsLanguageSetup || languagesUnavailable);
    if (needsLanguageSetup && user.needsLanguageSetup) {
      _languageGateIsFirstSetup = true;
    }
    if (_wasNeedsLanguageSetup && !needsLanguageSetup && auth.isLoggedIn) {
      final startTour = _languageGateIsFirstSetup;
      _languageGateIsFirstSetup = false;
      final userId = user?.id;
      // A new account's first language step ends on Cards, where its tour
      // starts; picking a language again (one no longer offered) ends on Learn.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _mutateHomeState(() => _currentIndex =
              startTour ? AppHomeTabIndex.cards : AppHomeTabIndex.learn);
          if (startTour && userId != null) _scheduleAppTour(userId);
        }
      });
    }
    _wasNeedsLanguageSetup = needsLanguageSetup;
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
    return needsLanguageSetup;
  }
}
