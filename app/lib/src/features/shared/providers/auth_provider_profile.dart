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

  Future<Map<String, dynamic>> uploadProfileImage(dynamic imageFile) async {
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
      final result = await AuthProfileApi.uploadUserProfileImage(imageFile);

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
        'message': 'Error uploading profile image: ${e.toString()}',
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

  /// Name, username and timezone. Email and password live in Firebase.
  Future<Map<String, dynamic>> updateUserProfile({
    String? username,
    String? fullName,
    String? timezone,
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
      final result = await AuthProfileApi.updateUserProfile(
        userId: _currentUser!.id,
        username: username,
        fullName: fullName,
        timezone: timezone,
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
        'message': 'Error updating profile: ${e.toString()}',
      };
    }
  }

  Future<Map<String, dynamic>> checkUsernameAvailability(
      String username) async {
    if (_currentUser == null) {
      return {
        'success': false,
        'available': false,
        'message': 'No user logged in',
      };
    }

    try {
      return await AuthProfileApi.checkUsernameAvailability(username);
    } catch (e) {
      return {
        'success': false,
        'available': false,
        'message': 'Error checking username: ${e.toString()}',
      };
    }
  }

  void syncTimezone() {
    if (_currentUser == null) return;
    final offsetMinutes = DateTime.now().timeZoneOffset.inMinutes;
    AuthProfileApi.updateUserProfile(timezone: 'offset:$offsetMinutes')
        .then((result) {
      if (result['success'] == true && result['user'] != null) {
        _currentUser = result['user'] as User;
        _saveUser(_currentUser!);
      }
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
