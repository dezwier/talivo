part of 'auth_provider.dart';

extension AuthProviderProfile on AuthProvider {
  Future<Map<String, dynamic>> updatePushPreferences({
    bool? pushCardCreationEnabled,
    bool? pushCardsDueEnabled,
    bool? pushDailyReminderEnabled,
    bool? pushTrophyEnabled,
    bool? pushSharingEnabled,
    bool? pushFriendRequestsEnabled,
    int? dailyReminderMinutes,
  }) async {
    if (_currentUser == null) {
      return {'success': false, 'message': 'No user logged in'};
    }
    try {
      final askedAt = await _sendLanguageChangeFirst();
      if (askedAt == null) return _noUser;
      final result = await AuthProfileApi.updatePushPreferences(
        pushCardCreationEnabled: pushCardCreationEnabled,
        pushCardsDueEnabled: pushCardsDueEnabled,
        pushDailyReminderEnabled: pushDailyReminderEnabled,
        pushTrophyEnabled: pushTrophyEnabled,
        pushSharingEnabled: pushSharingEnabled,
        pushFriendRequestsEnabled: pushFriendRequestsEnabled,
        dailyReminderMinutes: dailyReminderMinutes,
      );
      if (result['success'] == true && result['user'] != null) {
        final user = _fromServer(result['user'] as User, askedAt);
        _mutateAuthState(() {
          _currentUser = user;
        });
        await _saveUser(user);
      }
      return result;
    } catch (e) {
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }

  Future<Map<String, dynamic>> updateLeitnerConfig({
    int? intervalStartHours,
  }) async {
    if (_currentUser == null) {
      return {
        'success': false,
        'message': 'No user logged in',
      };
    }

    _mutateAuthState(() {
      _isLoading = true;
    });

    try {
      final askedAt = await _sendLanguageChangeFirst();
      if (askedAt == null) {
        _mutateAuthState(() => _isLoading = false);
        return _noUser;
      }
      final result = await AuthProfileApi.updateLeitnerConfig(
        _currentUser!.id,
        intervalStartHours,
      );

      if (result['success'] == true) {
        final user = _fromServer(result['user'] as User, askedAt);
        _currentUser = user;
        await _saveUser(user);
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
        'message': 'Error updating Leitner config: ${e.toString()}',
      };
    }
  }

  Future<Map<String, dynamic>> updateDailyGoal(int dailyGoal) async {
    if (_currentUser == null) {
      return {
        'success': false,
        'message': 'No user logged in',
      };
    }

    _mutateAuthState(() {
      _isLoading = true;
    });

    try {
      final askedAt = await _sendLanguageChangeFirst();
      if (askedAt == null) {
        _mutateAuthState(() => _isLoading = false);
        return _noUser;
      }
      final result = await AuthProfileApi.updateDailyGoal(
        _currentUser!.id,
        dailyGoal,
      );

      if (result['success'] == true) {
        final user = _fromServer(result['user'] as User, askedAt);
        _currentUser = user;
        await _saveUser(user);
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
        'message': 'Error updating daily goal: ${e.toString()}',
      };
    }
  }

  /// Username, full name and avatar (the Profile tab's Save). Email and
  /// password live in Firebase. Throws when the API refuses, or the user signed out before it went out.
  Future<void> saveProfile({String? username, String? fullName, String? avatar}) async {
    if (_currentUser == null) return;
    final askedAt = await _sendLanguageChangeFirst();
    if (askedAt == null) throw ApiException('No user logged in');
    final json = await accountApi.updateProfile(username: username, fullName: fullName, avatar: avatar);
    final user = _fromServer(User.fromJson(json), askedAt);
    _mutateAuthState(() => _currentUser = user);
    await _saveUser(user);
  }

  void syncTimezone() => unawaited(_refreshUserFromApi().catchError((_) {}));

  /// Sends the device timezone and saves the full user the API returns (the
  /// API has no plain "current user" read). Dropped if the user changed meanwhile. A change of
  /// languages that waits goes first.
  Future<void> _refreshUserFromApi() async {
    final userId = _currentUser?.id;
    if (userId == null) return;
    final askedAt = await _sendLanguageChangeFirst();
    if (askedAt == null) return;
    final offsetMinutes = DateTime.now().timeZoneOffset.inMinutes;
    final json = await accountApi
        .updateProfile(extra: {'timezone': 'offset:$offsetMinutes'});
    if (_currentUser?.id != userId) return;
    _currentUser = _fromServer(User.fromJson(json), askedAt);
    await _saveUser(_currentUser!);
  }

  Future<Map<String, dynamic>> registerSubscriptionFromPurchase({
    required String store,
    required String purchaseToken,
    String productId = 'premium',
    bool isRestore = false,
  }) async {
    if (_currentUser == null) {
      return {'success': false, 'message': 'No user logged in'};
    }
    try {
      final askedAt = await _sendLanguageChangeFirst();
      if (askedAt == null) return _noUser;
      final result = await AuthProfileApi.registerSubscription(
        store: store,
        purchaseToken: purchaseToken,
        productId: productId,
        isRestore: isRestore,
      );
      if (result['success'] == true && result['user'] != null) {
        final user = _fromServer(result['user'] as User, askedAt);
        _currentUser = user;
        await _saveUser(user);
        _mutateAuthState(() {});
      }
      return result;
    } catch (e) {
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }
}
