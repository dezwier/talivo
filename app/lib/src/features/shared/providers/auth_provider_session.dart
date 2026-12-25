part of 'auth_provider.dart';

/// Session side of [AuthProvider], called by its [AccountBackend] methods.
///
/// Credentials (email, Google, Apple, linking, password, email changes) live
/// in Firebase and are handled by `AccountController` from lfd_account.
extension AuthProviderSession on AuthProvider {
  Future<void> _startSession(String firebaseIdToken) async {
    _mutateAuthState(() => _isLoading = true);
    try {
      // AccountException on a refusal (409 email in use, 401), so lfd_account signs out.
      final grant = await appSession.start(firebaseIdToken);
      final user = User.fromJson(grant.user);
      _currentUser = user;
      await _saveUser(user);
      syncTimezone();
      unawaited(_restoreStorePurchases());
    } finally {
      _mutateAuthState(() => _isLoading = false);
    }
  }

  Future<void> logout() async {
    final userId = _currentUser?.id;
    _currentUser = null;
    _pushUserId = null;
    await LfdPush.unregister();
    await _clearSavedUser();
    // The next sign-in must not see this user's cached responses.
    await ApiResponseCache.instance.clearForUser(userId);
    AnswerStreak.reset();
    _mutateAuthState(() {});
  }

  Future<void> _deleteAllData() async {
    _mutateAuthState(() => _isLoading = true);
    try {
      await accountApi.deleteData();
      // Same resets as another account (see [userDataKey]), then the fresh user.
      _dataResets++;
      await ApiResponseCache.instance.clearForUser(_currentUser?.id);
      AnswerStreak.reset();
      await _refreshUserFromApi().catchError((_) {});
    } finally {
      _mutateAuthState(() => _isLoading = false);
    }
  }

  Future<void> _deleteAccount() async {
    _mutateAuthState(() => _isLoading = true);
    try {
      await accountApi.deleteAccount();
      // Requests still in flight now get 401s: not "session expired". The
      // sign-out that follows (AccountController.deleteAccount) clears the rest.
      await appSession.endQuietly();
    } finally {
      _mutateAuthState(() => _isLoading = false);
    }
  }
}
