part of 'auth_provider.dart';

/// Session side of [AuthProvider], called by its [AccountBackend] methods.
///
/// Credentials (email, Google, Apple, linking, password, email changes) live
/// in Firebase and are handled by `AccountController` from lfd_account.
extension AuthProviderSession on AuthProvider {
  Future<void> _startSession(String firebaseIdToken) async {
    _mutateAuthState(() => _isLoading = true);
    try {
      final User user;
      try {
        user = await AuthTokenExchange.exchangeFirebaseToken(firebaseIdToken);
      } on HttpException catch (e) {
        // SPEC.md: 409 email_in_use; 401 the token was refused.
        if (e.statusCode == 409) {
          throw const AccountException(
            AccountError.emailInUse,
            'This email already has an account. Sign in with your original '
            'method, then link this one in Account settings.',
          );
        }
        if (e.statusCode == 401) {
          throw const AccountException(AccountError.unknown, 'Please sign in again.');
        }
        rethrow;
      }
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
    await LfdPush.unregister();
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
