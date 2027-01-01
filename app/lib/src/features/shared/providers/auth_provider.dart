import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lfd_account/lfd_account.dart';
import 'package:lfd_notifications/lfd_notifications.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/app_session.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/learn/data/lesson_pack_store.dart';
import 'package:archipelago/src/features/membership/data/premium_products.dart';
import 'package:archipelago/src/features/shared/data/answer_streak.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/data/language_change_store.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/data/auth_profile_api.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';

part 'auth_provider_languages.dart';
part 'auth_provider_session.dart';
part 'auth_provider_profile.dart';

/// Global state provider for authentication and user data.
///
/// The [AccountBackend] for `AccountController` (lfd_account): Firebase
/// handles credentials, the shared [appSession] the token and the stored
/// user; this class holds the Talivo user.
class AuthProvider extends ChangeNotifier implements AccountBackend {

  User? _currentUser;
  bool _isLoading = false;
  bool _isInitializing = true;
  int _dataResets = 0;

  /// The user whose push token this launch already sent ([_registerPush]).
  int? _pushUserId;

  /// The switch of languages made without a connection that the API does not have yet, as
  /// [LanguageChangeStore] keeps it. The pair of [_currentUser] is then the device's.
  LanguageChange? _languageChange;

  /// Counts the changes that waited and that the API took; its listeners are told after those of
  /// this provider. What the API chose for the account before that was for another pair.
  final ValueNotifier<int> languageChangesSent = ValueNotifier(0);

  /// Counts the changes of the pair, for answers of the API asked for before one ([_fromServer]).
  int _pairChanges = 0;

  /// The change of languages being sent now.
  Future<void>? _languageRequest;
  String? _languageChangeRefusal;

  User? get currentUser => _currentUser;

  /// A switch of languages made without a connection waits to be sent ([sendLanguageChange]).
  bool get languageChangeWaiting => _languageChange != null;

  /// Changes on sign-in, sign-out, another account and "Delete my data".
  /// Per-user caches and state start over when it changes.
  (int, int)? get userDataKey =>
      _currentUser == null ? null : (_currentUser!.id, _dataResets);
  bool get isLoggedIn => _currentUser != null;
  bool get isLoading => _isLoading;
  bool get isInitializing => _isInitializing;

  AuthProvider() {
    _initialized = _loadSavedUser();
  }

  late final Future<void> _initialized;

  /// Completes once the saved session is loaded; then the session can be renewed.
  Future<void> get initialized => _initialized;

  Future<void> _loadSavedUser() async {
    try {
      final json = await sessionStore.user();
      final user = json == null ? null : User.fromJson(json);
      final change = user == null ? null : await LanguageChangeStore.read(user.id);
      // A later login or test override can finish first; don't clobber it.
      if (!_isInitializing) return;
      _currentUser = user;
      // A renewed session saves the server's user, with the pair from before the change.
      _takeWaitingChange(change);
      if (user != null) {
        syncTimezone();
        _registerPush(user.id);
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

  /// Sends this device's push token to the API (shared lfd_notifications), once
  /// per user per launch: the user is saved again on every profile change and
  /// restored purchase. LfdPush re-sends the token itself when FCM rotates it.
  void _registerPush(int userId) {
    if (_pushUserId == userId) return;
    _pushUserId = userId;
    LfdPush.register(
      (token, platform) => ApiClient().post(
        '/auth/device-token',
        body: {'token': token, 'platform': platform},
      ),
    );
  }

  Future<void> _saveUser(User user) async {
    try {
      await sessionStore.saveUser(user.toJson());
      _registerPush(user.id);
    } catch (e) {
      // If saving fails, continue anyway
    }
  }

  Future<void> _clearSavedUser() async {
    try {
      await appSession.end();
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
    if (user?.id != _currentUser?.id) _languageChange = null;
    _currentUser = user;
    _isInitializing = false;
    notifyListeners();
  }
}
