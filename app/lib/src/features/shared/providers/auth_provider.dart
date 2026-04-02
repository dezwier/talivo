import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/data/auth_service.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
// Using stub so app runs without valid Firebase config (avoids iOS crash on invalid GOOGLE_APP_ID).
// To enable push: use push_notification_service_firebase.dart and valid GoogleService-Info.plist.
import 'package:archipelago/src/features/shared/services/push_notification_service_firebase.dart' as push;

/// Global state provider for authentication and user data
class AuthProvider extends ChangeNotifier {
  User? _currentUser;
  bool _isLoading = false;
  bool _isInitializing = true;

  User? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;
  bool get isLoading => _isLoading;
  bool get isInitializing => _isInitializing;

  /// After account deletion, 401s are expected; do not show "Session expired" (misleading).
  DateTime? _suppressSessionExpiredSnackUntil;

  bool get shouldSuppressSessionExpiredSnack =>
      _suppressSessionExpiredSnackUntil != null &&
      DateTime.now().isBefore(_suppressSessionExpiredSnackUntil!);

  AuthProvider() {
    _loadSavedUser();
  }

  /// Load user from SharedPreferences
  Future<void> _loadSavedUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userJson = prefs.getString('current_user');
      if (userJson != null) {
        // Verify that a token exists - if not, clear the user
        final hasToken = await TokenStorage.hasToken();
        if (hasToken) {
          final userMap = jsonDecode(userJson) as Map<String, dynamic>;
          _currentUser = User.fromJson(userMap);
          syncTimezone(); // refresh timezone on app start (e.g. after travel)
          push.PushNotificationService.registerTokenIfLoggedIn();
        } else {
          // No token found - clear saved user (might be from before JWT was implemented)
          _currentUser = null;
          await prefs.remove('current_user');
        }
      } else {
        _currentUser = null;
      }
    } catch (e) {
      _currentUser = null;
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  /// Save user to SharedPreferences
  Future<void> _saveUser(User user) async {
    _suppressSessionExpiredSnackUntil = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('current_user', jsonEncode(user.toJson()));
      push.PushNotificationService.registerTokenIfLoggedIn();
    } catch (e) {
      // If saving fails, continue anyway
    }
  }

  /// Clear saved user from SharedPreferences
  Future<void> _clearSavedUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('current_user');
      // Also clear JWT token
      await TokenStorage.clearToken();
    } catch (e) {
      // If clearing fails, continue anyway
    }
  }

  /// Login with email and password (Firebase Auth)
  Future<Map<String, dynamic>> login(String email, String password) async {
    _isLoading = true;
    notifyListeners();

    try {
      final result = await AuthService.login(email, password);
      
      if (result['success'] == true) {
        final user = result['user'] as User;
        // Verify token was saved before setting user
        final hasToken = await TokenStorage.hasToken();
        if (hasToken) {
          _currentUser = user;
          await _saveUser(user);
          syncTimezone(); // so daily quota uses user's timezone
        } else {
          // Token wasn't saved - login failed
          _isLoading = false;
          notifyListeners();
          return {
            'success': false,
            'message': 'Failed to save authentication token. Please try again.',
          };
        }
      }
      
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': 'Error during login: ${e.toString()}',
      };
    }
  }

  /// Login with Google (Firebase: sign in with Google credential then exchange for app JWT).
  /// Pass [idToken] and [accessToken] from OAuthSignInService.signInWithGoogle().
  Future<Map<String, dynamic>> loginWithGoogle(
    String idToken, {
    String? accessToken,
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    _isLoading = true;
    try {
      final result = await AuthService.loginWithGoogle(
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
          syncTimezone(); // so daily quota uses user's timezone
        } else {
          _isLoading = false;
          notifyListeners();
          return {'success': false, 'message': 'Failed to save authentication token.'};
        }
      }
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  /// Login with Apple (Firebase: sign in with Apple credential then exchange for app JWT).
  /// Pass [idToken], [rawNonce], and [authorizationCode] from OAuthSignInService.signInWithApple().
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
      final result = await AuthService.loginWithApple(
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
          syncTimezone(); // so daily quota uses user's timezone
        } else {
          _isLoading = false;
          notifyListeners();
          return {'success': false, 'message': 'Failed to save authentication token.'};
        }
      }
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  /// Register a new user
  Future<Map<String, dynamic>> register(
    String username,
    String email,
    String password,
    String nativeLanguage,
    String? learningLanguage,
  ) async {
    _isLoading = true;
    notifyListeners();

    try {
      final result = await AuthService.register(
        username,
        email,
        password,
        nativeLanguage,
        learningLanguage,
      );
      
      if (result['success'] == true) {
        final user = result['user'] as User;
        _currentUser = user;
        await _saveUser(user);
        syncTimezone(); // so daily quota uses user's timezone
      }
      
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': 'Error during registration: ${e.toString()}',
      };
    }
  }

  /// Send password reset email (Firebase). Returns success/error map.
  Future<Map<String, dynamic>> sendPasswordResetEmail(String email) async {
    try {
      final result = await AuthService.sendPasswordResetEmail(email);
      return result;
    } catch (e) {
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  /// Logout the current user
  Future<void> logout() async {
    final userId = _currentUser?.id;
    _currentUser = null;
    await _clearSavedUser();
    await ApiResponseCache.instance.clearForUser(userId);
    notifyListeners();
  }

  /// Update user languages
  Future<Map<String, dynamic>> updateUserLanguages(
    String? langNative,
    String? langLearning,
  ) async {
    if (_currentUser == null) {
      return {
        'success': false,
        'message': 'No user logged in',
      };
    }

    _isLoading = true;
    notifyListeners();

    try {
      final result = await AuthService.updateUserLanguages(
        _currentUser!.id,
        langNative,
        langLearning,
      );
      
      if (result['success'] == true) {
        final user = result['user'] as User;
        _currentUser = user;
        await _saveUser(user);
      }
      
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': 'Error updating languages: ${e.toString()}',
      };
    }
  }

  /// Update push notification preferences
  Future<Map<String, dynamic>> updatePushPreferences({
    bool? pushCardCreationEnabled,
    bool? pushCardsDueEnabled,
    bool? pushDailyReminderEnabled,
    bool? pushTrophyEnabled,
    int? dailyReminderMinutes,
  }) async {
    if (_currentUser == null) {
      return {'success': false, 'message': 'No user logged in'};
    }
    try {
      final result = await AuthService.updatePushPreferences(
        pushCardCreationEnabled: pushCardCreationEnabled,
        pushCardsDueEnabled: pushCardsDueEnabled,
        pushDailyReminderEnabled: pushDailyReminderEnabled,
        pushTrophyEnabled: pushTrophyEnabled,
        dailyReminderMinutes: dailyReminderMinutes,
      );
      if (result['success'] == true && result['user'] != null) {
        final user = result['user'] as User;
        _currentUser = user;
        notifyListeners();
        await _saveUser(user);
      }
      return result;
    } catch (e) {
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  /// Update Leitner configuration (Fibonacci only, no bin cap)
  Future<Map<String, dynamic>> updateLeitnerConfig({
    int? intervalStartHours,
  }) async {
    if (_currentUser == null) {
      return {
        'success': false,
        'message': 'No user logged in',
      };
    }

    _isLoading = true;
    notifyListeners();

    try {
      final result = await AuthService.updateLeitnerConfig(
        _currentUser!.id,
        intervalStartHours,
      );
      
      if (result['success'] == true) {
        final user = result['user'] as User;
        _currentUser = user;
        await _saveUser(user);
      }
      
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': 'Error updating Leitner config: ${e.toString()}',
      };
    }
  }

  /// Upload user profile image
  Future<Map<String, dynamic>> uploadProfileImage(dynamic imageFile) async {
    if (_currentUser == null) {
      return {
        'success': false,
        'message': 'No user logged in',
      };
    }

    _isLoading = true;
    notifyListeners();

    try {
      final result = await AuthService.uploadUserProfileImage(
        imageFile,
      );
      
      if (result['success'] == true) {
        final user = result['user'] as User;
        _currentUser = user;
        await _saveUser(user);
      }
      
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': 'Error uploading profile image: ${e.toString()}',
      };
    }
  }

  /// Delete user data
  Future<Map<String, dynamic>> deleteUserData() async {
    if (_currentUser == null) {
      return {
        'success': false,
        'message': 'No user logged in',
      };
    }

    _isLoading = true;
    notifyListeners();

    try {
      final result = await AuthService.deleteUserData(_currentUser!.id);
      
      if (result['success'] == true) {
        // Don't logout, just refresh user data
        await _loadSavedUser();
      }
      
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': 'Error deleting user data: ${e.toString()}',
      };
    }
  }

  /// Delete all user data but keep the account. On success, refreshes current user.
  Future<Map<String, dynamic>> deleteAllDataKeepAccount() async {
    if (_currentUser == null) {
      return {
        'success': false,
        'message': 'No user logged in',
      };
    }

    _isLoading = true;
    notifyListeners();

    try {
      final result = await AuthService.deleteAllDataKeepAccount();
      if (result['success'] == true) {
        await _loadSavedUser();
      }
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': 'Error deleting all data: ${e.toString()}',
      };
    }
  }

  /// Permanently delete the current user's account. On success, signs out.
  Future<Map<String, dynamic>> deleteAccount() async {
    if (_currentUser == null) {
      return {
        'success': false,
        'message': 'No user logged in',
      };
    }

    _isLoading = true;
    notifyListeners();

    try {
      final result = await AuthService.deleteAccount();
      if (result['success'] == true) {
        // Drop JWT immediately so in-flight requests stop using a token the server
        // no longer accepts (avoids a 401 storm and many "Session expired" snackbars).
        await TokenStorage.clearToken();
        _suppressSessionExpiredSnackUntil =
            DateTime.now().add(const Duration(seconds: 8));
        ApiClient.beginSuppressSessionExpired();
        // Defer full logout so route/sheet teardown and dependents fully settle (avoids
        // brief red screen / "dependent.EMPTY" when switching profile → auth view).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Future<void>.delayed(const Duration(milliseconds: 150), () async {
            try {
              _isLoading = false;
              await logout();
            } finally {
              ApiClient.endSuppressSessionExpired();
            }
          });
        });
        return result;
      }
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': 'Error deleting account: ${e.toString()}',
      };
    }
  }

  /// Update daily goal
  Future<Map<String, dynamic>> updateDailyGoal(int dailyGoal) async {
    if (_currentUser == null) {
      return {
        'success': false,
        'message': 'No user logged in',
      };
    }

    _isLoading = true;
    notifyListeners();

    try {
      final result = await AuthService.updateDailyGoal(
        _currentUser!.id,
        dailyGoal,
      );
      
      if (result['success'] == true) {
        final user = result['user'] as User;
        _currentUser = user;
        await _saveUser(user);
      }
      
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': 'Error updating daily goal: ${e.toString()}',
      };
    }
  }

  /// Update user profile
  Future<Map<String, dynamic>> updateUserProfile({
    String? username,
    String? email,
    String? password,
    String? currentPassword,
    String? fullName,
    String? timezone,
  }) async {
    if (_currentUser == null) {
      return {
        'success': false,
        'message': 'No user logged in',
      };
    }

    _isLoading = true;
    notifyListeners();

    try {
      final result = await AuthService.updateUserProfile(
        userId: _currentUser!.id,
        username: username,
        email: email,
        password: password,
        currentPassword: currentPassword,
        fullName: fullName,
        timezone: timezone,
      );
      
      if (result['success'] == true) {
        final user = result['user'] as User;
        _currentUser = user;
        await _saveUser(user);
      }
      
      _isLoading = false;
      notifyListeners();
      return result;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': 'Error updating profile: ${e.toString()}',
      };
    }
  }

  /// Check username availability
  Future<Map<String, dynamic>> checkUsernameAvailability(String username) async {
    if (_currentUser == null) {
      return {
        'success': false,
        'available': false,
        'message': 'No user logged in',
      };
    }

    try {
      final result = await AuthService.checkUsernameAvailability(username);
      return result;
    } catch (e) {
      return {
        'success': false,
        'available': false,
        'message': 'Error checking username: ${e.toString()}',
      };
    }
  }

  /// Sync device timezone to server (for daily quota "today"). Fire-and-forget; no loading state.
  void syncTimezone() {
    if (_currentUser == null) return;
    final offsetMinutes = DateTime.now().timeZoneOffset.inMinutes;
    AuthService.updateUserProfile(timezone: 'offset:$offsetMinutes').then((result) {
      if (result['success'] == true && result['user'] != null) {
        _currentUser = result['user'] as User;
        _saveUser(_currentUser!);
        notifyListeners();
      }
    }).catchError((_) {});
  }

  /// Refresh user data from SharedPreferences
  Future<void> refreshUser() async {
    await _loadSavedUser();
  }

  /// Get linked auth providers for the current user
  Future<List<String>> getLinkedAccounts() async {
    if (_currentUser == null) return [];
    final result = await AuthService.getLinkedAccounts();
    if (result['success'] == true && result['providers'] != null) {
      return result['providers'] as List<String>;
    }
    return [];
  }

  /// Link Google account (requires current user)
  Future<Map<String, dynamic>> linkGoogle(String idToken, [String? accessToken]) async {
    if (_currentUser == null) {
      return {'success': false, 'message': 'No user logged in'};
    }
    return AuthService.linkGoogle(idToken, accessToken);
  }

  /// Link Apple account (requires current user). Pass [rawNonce] and [authorizationCode] from Apple sign-in (same as login).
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
    return AuthService.linkApple(
      idToken: idToken,
      rawNonce: rawNonce,
      authorizationCode: authorizationCode,
      email: email,
      fullName: fullName,
    );
  }

  /// Unlink an auth provider
  Future<Map<String, dynamic>> unlinkProvider(String provider) async {
    if (_currentUser == null) {
      return {'success': false, 'message': 'No user logged in'};
    }
    return AuthService.unlinkProvider(provider);
  }

  /// Register subscription from store purchase (e.g. after Google Play buy). Updates current user on success.
  Future<Map<String, dynamic>> registerSubscriptionFromPurchase({
    required String store,
    required String purchaseToken,
    String productId = 'premium',
  }) async {
    if (_currentUser == null) {
      return {'success': false, 'message': 'No user logged in'};
    }
    try {
      final result = await AuthService.registerSubscription(
        store: store,
        purchaseToken: purchaseToken,
        productId: productId,
      );
      if (result['success'] == true && result['user'] != null) {
        final user = result['user'] as User;
        _currentUser = user;
        await _saveUser(user);
        notifyListeners();
      }
      return result;
    } catch (e) {
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }
}

