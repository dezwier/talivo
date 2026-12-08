part of 'auth_provider.dart';

extension AuthProviderProfile on AuthProvider {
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

    // Do not flip global [_isLoading] — language switches already freeze Cards/Learn
    // and a global spinner churns unrelated listeners for the whole PATCH.
    try {
      final result = await AuthProfileApi.updateUserLanguages(
        _currentUser!.id,
        langNative,
        langLearning,
      );

      if (result['success'] == true) {
        final user = result['user'] as User;
        _mutateAuthState(() {
          _currentUser = user;
        });
        await _saveUser(user);
      }

      return result;
    } catch (e) {
      return {
        'success': false,
        'message': 'Error updating languages: ${e.toString()}',
      };
    }
  }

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
        final user = result['user'] as User;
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
      final result = await AuthProfileApi.updateLeitnerConfig(
        _currentUser!.id,
        intervalStartHours,
      );

      if (result['success'] == true) {
        final user = result['user'] as User;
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

  /// The photo, through the shared account calls (lfd_account `AccountApi`).
  Future<Map<String, dynamic>> uploadProfileImage(
      ({List<int> bytes, String filename}) image) async {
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
      final user = User.fromJson(await accountApi.uploadProfileImage(
        image.bytes,
        filename: image.filename,
      ));
      _currentUser = user;
      await _saveUser(user);
      return {
        'success': true,
        'user': user,
        'message': 'Profile image uploaded successfully',
      };
    } catch (e) {
      return {
        'success': false,
        'message': accountErrorMessage(e),
      };
    } finally {
      _mutateAuthState(() {
        _isLoading = false;
      });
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
      final result = await AuthProfileApi.updateDailyGoal(
        _currentUser!.id,
        dailyGoal,
      );

      if (result['success'] == true) {
        final user = result['user'] as User;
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

  /// Username and full name (the Profile tab's Save). Email and password
  /// live in Firebase. Throws when the API refuses.
  Future<void> saveProfile({String? username, String? fullName}) async {
    if (_currentUser == null) return;
    final user = User.fromJson(
      await accountApi.updateProfile(username: username, fullName: fullName),
    );
    _mutateAuthState(() => _currentUser = user);
    await _saveUser(user);
  }

  void syncTimezone() {
    if (_currentUser == null) return;
    final offsetMinutes = DateTime.now().timeZoneOffset.inMinutes;
    accountApi
        .updateProfile(extra: {'timezone': 'offset:$offsetMinutes'})
        .then((json) {
      _currentUser = User.fromJson(json);
      _saveUser(_currentUser!);
    }).catchError((_) {});
  }

  Future<void> refreshUser() async {
    await _loadSavedUser();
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
      final result = await AuthProfileApi.registerSubscription(
        store: store,
        purchaseToken: purchaseToken,
        productId: productId,
        isRestore: isRestore,
      );
      if (result['success'] == true && result['user'] != null) {
        final user = result['user'] as User;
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
