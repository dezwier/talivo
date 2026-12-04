part of 'auth_provider.dart';

/// Session side of [AuthProvider], called by its [AccountBackend] methods.
///
/// Credentials (email, Google, Apple, linking, password, email changes) live
/// in Firebase and are handled by `AccountController` from lfd_account.
extension AuthProviderSession on AuthProvider {
  Future<void> _startSession(String firebaseIdToken) async {
    _mutateAuthState(() => _isLoading = true);
    try {
      final user = await AuthTokenExchange.exchangeFirebaseToken(firebaseIdToken);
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
    await _clearSavedUser();
    await _sessionPolicy.clearResponseCacheForUser(userId);
    _sessionPolicy.endAccountDeletionWindow();
    _mutateAuthState(() {});
  }

  Future<void> _deleteAllData() async {
    _mutateAuthState(() => _isLoading = true);
    try {
      _throwUnlessSuccess(await AuthProfileApi.deleteAllDataKeepAccount());
      await _loadSavedUser();
    } finally {
      _mutateAuthState(() => _isLoading = false);
    }
  }

  Future<void> _deleteAccount() async {
    _mutateAuthState(() => _isLoading = true);
    try {
      _throwUnlessSuccess(await AuthProfileApi.deleteAccount());
      // Requests still in flight now get 401s; don't show "session expired".
      // logout() (via AccountController.signOut) ends the window.
      await _sessionPolicy.beginAccountDeletionWindow();
    } finally {
      _mutateAuthState(() => _isLoading = false);
    }
  }

  static void _throwUnlessSuccess(Map<String, dynamic> result) {
    if (result['success'] != true) {
      throw ApiException(result['message'] as String? ?? 'Something went wrong. Try again.');
    }
  }
}
