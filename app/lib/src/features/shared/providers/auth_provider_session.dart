part of 'auth_provider.dart';

extension AuthProviderSession on AuthProvider {
  /// Login with email and password (Firebase Auth)
  Future<Map<String, dynamic>> login(String email, String password) async {
    _mutateAuthState(() {
      _isLoading = true;
    });

    try {
      final result = await AuthTokenExchange.login(email, password);

      if (result['success'] == true) {
        final user = result['user'] as User;
        final hasToken = await TokenStorage.hasToken();
        if (hasToken) {
          _currentUser = user;
          await _saveUser(user);
          syncTimezone();
          unawaited(_restoreStorePurchases());
        } else {
          _mutateAuthState(() {
            _isLoading = false;
          });
          return {
            'success': false,
            'message': 'Failed to save authentication token. Please try again.',
          };
        }
      }

      _mutateAuthState(() {
        _isLoading = false;
      });
      return result;
    } catch (e) {
      _mutateAuthState(() {
        _isLoading = false;
      });
      return {
        'success': false,
        'message': 'Error during login: ${e.toString()}',
      };
    }
  }

  Future<Map<String, dynamic>> loginWithGoogle(
    String idToken, {
    String? accessToken,
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    _isLoading = true;
    try {
      final result = await AuthOAuthActions.loginWithGoogle(
        idToken,
        accessToken ?? '',
        nativeLanguage: nativeLanguage,
        learningLanguage: learningLanguage,
        loginOnly: loginOnly,
      );
      if (result['success'] == true) {
        final user = result['user'] as User;
        final hasToken = await TokenStorage.hasToken();
        if (hasToken) {
          _currentUser = user;
          await _saveUser(user);
          syncTimezone();
          unawaited(_restoreStorePurchases());
        } else {
          _mutateAuthState(() {
            _isLoading = false;
          });
          return {
            'success': false,
            'message': 'Failed to save authentication token.',
          };
        }
      }
      _mutateAuthState(() {
        _isLoading = false;
      });
      return result;
    } catch (e) {
      _mutateAuthState(() {
        _isLoading = false;
      });
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  Future<Map<String, dynamic>> loginWithApple({
    required String idToken,
    required String rawNonce,
    String? authorizationCode,
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    _isLoading = true;
    try {
      final result = await AuthOAuthActions.loginWithApple(
        appleIdToken: idToken,
        appleRawNonce: rawNonce,
        appleAuthorizationCode: authorizationCode,
        nativeLanguage: nativeLanguage,
        learningLanguage: learningLanguage,
        loginOnly: loginOnly,
      );
      if (result['success'] == true) {
        final user = result['user'] as User;
        final hasToken = await TokenStorage.hasToken();
        if (hasToken) {
          _currentUser = user;
          await _saveUser(user);
          syncTimezone();
          unawaited(_restoreStorePurchases());
        } else {
          _mutateAuthState(() {
            _isLoading = false;
          });
          return {
            'success': false,
            'message': 'Failed to save authentication token.',
          };
        }
      }
      _mutateAuthState(() {
        _isLoading = false;
      });
      return result;
    } catch (e) {
      _mutateAuthState(() {
        _isLoading = false;
      });
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  Future<Map<String, dynamic>> register(
    String username,
    String email,
    String password,
  ) async {
    _mutateAuthState(() {
      _isLoading = true;
    });

    try {
      final result = await AuthTokenExchange.register(
        username,
        email,
        password,
      );

      if (result['success'] == true) {
        final user = result['user'] as User;
        _currentUser = user;
        await _saveUser(user);
        syncTimezone();
        unawaited(_restoreStorePurchases());
      }

      _mutateAuthState(() {
        _isLoading = false;
      });
      return result;
    } catch (e) {
      _mutateAuthState(() {
        _isLoading = false;
      });
      return {
        'success': false,
        'message': 'Error during registration: ${e.toString()}',
      };
    }
  }

  Future<Map<String, dynamic>> sendPasswordResetEmail(String email) async {
    try {
      return await AuthTokenExchange.sendPasswordResetEmail(email);
    } catch (e) {
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  Future<void> logout() async {
    final userId = _currentUser?.id;
    _currentUser = null;
    await _clearSavedUser();
    await _sessionPolicy.clearResponseCacheForUser(userId);
    _mutateAuthState(() {});
  }

  Future<List<String>> getLinkedAccounts() async {
    if (_currentUser == null) return [];
    final result = await AuthOAuthActions.getLinkedAccounts();
    if (result['success'] == true && result['providers'] != null) {
      return result['providers'] as List<String>;
    }
    return [];
  }

  Future<Map<String, dynamic>> linkGoogle(
    String idToken, [
    String? accessToken,
  ]) async {
    if (_currentUser == null) {
      return {'success': false, 'message': 'No user logged in'};
    }
    return AuthOAuthActions.linkGoogle(idToken, accessToken);
  }

  Future<Map<String, dynamic>> linkApple({
    required String idToken,
    required String rawNonce,
    required String authorizationCode,
    String? email,
    String? fullName,
  }) async {
    if (_currentUser == null) {
      return {'success': false, 'message': 'No user logged in'};
    }
    return AuthOAuthActions.linkApple(
      idToken: idToken,
      rawNonce: rawNonce,
      authorizationCode: authorizationCode,
      email: email,
      fullName: fullName,
    );
  }

  Future<Map<String, dynamic>> unlinkProvider(String provider) async {
    if (_currentUser == null) {
      return {'success': false, 'message': 'No user logged in'};
    }
    return AuthOAuthActions.unlinkProvider(provider);
  }
}
