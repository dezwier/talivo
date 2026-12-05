import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:lfd_notifications/lfd_notifications.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/membership/data/premium_products.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/data/auth_profile_api.dart';
import 'package:archipelago/src/features/profile/data/auth_token_exchange.dart';
import 'package:archipelago/src/features/shared/data/auth_local_store.dart';
import 'package:archipelago/src/features/shared/providers/auth_session_policy.dart';

part 'auth_provider_session.dart';
part 'auth_provider_profile.dart';

/// Global state provider for authentication and user data.
///
/// The [AccountBackend] for `AccountController` (lfd_account): Firebase
/// handles credentials, this class holds the Talivo session and user.
class AuthProvider extends ChangeNotifier implements AccountBackend {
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
    _initialized = _loadSavedUser();
  }

  late final Future<void> _initialized;

  /// Completes once the saved session is loaded; then the session can be renewed.
  Future<void> get initialized => _initialized;

  Future<void> _loadSavedUser() async {
    try {
      final user = await _localStore.loadUserIfTokenExists();
      // A later login or test override can finish first; don't clobber it.
      if (!_isInitializing) return;
      _currentUser = user;
      if (user != null) {
        syncTimezone();
        _registerPush();
      }
    } catch (e) {
      if (!_isInitializing) return;
      _currentUser = null;
    } finally {
      if (_isInitializing) {
        _isInitializing = false;
        notifyListeners();
        _startStorePurchaseListener();
      }
    }
  }

  void _startStorePurchaseListener() {
    SubscriptionPurchaseService.startListening(
      onVerifiedPurchase: ({
        required String store,
        required String purchaseToken,
        required String productId,
        required bool isRestore,
      }) async {
        final result = await registerSubscriptionFromPurchase(
          store: store,
          purchaseToken: purchaseToken,
          productId: productId,
          isRestore: isRestore,
        );
        return result['success'] == true;
      },
    );
    if (_currentUser != null) {
      unawaited(_restoreStorePurchases());
    }
  }

  Future<void> _restoreStorePurchases() async {
    try {
      await SubscriptionPurchaseService.restorePurchases();
    } catch (_) {
      // Restore is best-effort; unfinished transactions still arrive on the listener.
    }
  }

  /// Sends this device's push token to the API (shared lfd_notifications).
  void _registerPush() {
    LfdPush.register(
      (token, platform) => ApiClient().post(
        '/auth/device-token',
        body: {'token': token, 'platform': platform},
      ),
    );
  }

  Future<void> _saveUser(User user) async {
    _sessionPolicy.clearSuppression();
    try {
      await _localStore.saveUser(user);
      _registerPush();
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

  @override
  Future<void> signedIn(String firebaseIdToken) => _startSession(firebaseIdToken);

  @override
  Future<void> signedOut() => logout();

  @override
  Future<void> deleteData() => _deleteAllData();

  @override
  Future<void> deleteAccount() => _deleteAccount();

  @visibleForTesting
  void debugSetCurrentUserForTest(User? user) {
    _currentUser = user;
    _isInitializing = false;
    notifyListeners();
  }
}
