part of 'app_home.dart';

extension _AppHomeAuthBootstrapCoordinator on _TalivoAppHomeState {
  void _scheduleInitialTabIfNeeded(AuthProvider auth) {
    if (auth.isInitializing || _initialTabScheduled) return;
    _initialTabScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _mutateHomeState(() => _currentIndex = auth.isLoggedIn ? 2 : 3);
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
      _startupPreloadPhase = _StartupPreloadPhase.idle;
      _startupCycleColdRestart = false;
      _didSetSplashReadyForLoggedOut = false;
      _didSetSplashReadyForLoggedIn = false;
      _wasNeedsLanguageSetup = false;
      _clearStartupPreloadTimers();
      _currentIndex = 3;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final authNow = Provider.of<AuthProvider>(context, listen: false);
        if (authNow.currentUser != null) return;
        final splashHold =
            Provider.of<SplashHoldProvider>(context, listen: false);
        splashHold.reset();
        splashHold.setInitialPageReady(true);
      });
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

  bool _syncLanguageGateSplash(AuthProvider auth, LanguagesProvider languagesProvider) {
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
    if (_wasNeedsLanguageSetup && !needsLanguageSetup && auth.isLoggedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _mutateHomeState(() => _currentIndex = 1);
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
