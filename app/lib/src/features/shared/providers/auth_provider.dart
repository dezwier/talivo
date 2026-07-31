import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/data/auth_oauth_actions.dart';
import 'package:archipelago/src/features/profile/data/auth_profile_api.dart';
import 'package:archipelago/src/features/profile/data/auth_token_exchange.dart';
import 'package:archipelago/src/features/shared/data/auth_local_store.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';
import 'package:archipelago/src/features/shared/providers/auth_session_policy.dart';
import 'package:archipelago/src/features/shared/services/push_notification_service_firebase.dart'
    as push;

part 'auth_provider_session.dart';
part 'auth_provider_profile.dart';

/// Global state provider for authentication and user data.
class AuthProvider extends ChangeNotifier {
  final AuthLocalStore _localStore = AuthLocalStore();
  final AuthSessionPolicy _sessionPolicy = AuthSessionPolicy();

  User? _currentUser;
  bool _isLoading = false;
  bool _isInitializing = true;

  User? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;
  bool get isLoading => _isLoading;
  bool get isInitializing => _isInitializing;

  bool get shouldSuppressSessionExpiredSnack =>
      _sessionPolicy.shouldSuppressSessionExpiredSnack;

  AuthProvider() {
    _loadSavedUser();
  }

  Future<void> _loadSavedUser() async {
    try {
      final user = await _localStore.loadUserIfTokenExists();
      _currentUser = user;
      if (user != null) {
        syncTimezone();
        push.PushNotificationService.registerTokenIfLoggedIn();
      }
    } catch (e) {
      _currentUser = null;
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  Future<void> _saveUser(User user) async {
    _sessionPolicy.clearSuppression();
    try {
      await _localStore.saveUser(user);
      push.PushNotificationService.registerTokenIfLoggedIn();
    } catch (e) {
      // If saving fails, continue anyway
    }
  }

  Future<void> _clearSavedUser() async {
    try {
      await _localStore.clearUser();
    } catch (e) {
      // If clearing fails, continue anyway
    }
  }

  void _mutateAuthState(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  /// Applies a profile API [user] only when the session is still [requestedUserId].
  /// Prevents in-flight updates from restoring a prior account after logout/switch.
  Future<bool> _applyUserIfSessionMatches(User user, int requestedUserId) async {
    if (_currentUser?.id != requestedUserId) return false;
    _currentUser = user;
    await _saveUser(user);
    return true;
  }
}
