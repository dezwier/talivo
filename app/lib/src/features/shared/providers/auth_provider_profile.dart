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

    _mutateAuthState(() {
      _isLoading = true;
    });

    try {
      final result = await AuthProfileApi.updateUserLanguages(
        _currentUser!.id,
        langNative,
        langLearning,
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

  Future<Map<String, dynamic>> deleteUserData() async {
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
      final result = await AuthProfileApi.deleteUserData(_currentUser!.id);

      if (result['success'] == true) {
        await _loadSavedUser();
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
        'message': 'Error deleting user data: ${e.toString()}',
      };
    }
  }

  Future<Map<String, dynamic>> deleteAllDataKeepAccount() async {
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
      final result = await AuthProfileApi.deleteAllDataKeepAccount();
      if (result['success'] == true) {
        await _loadSavedUser();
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
        'message': 'Error deleting all data: ${e.toString()}',
      };
    }
  }

  Future<Map<String, dynamic>> deleteAccount() async {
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
      final result = await AuthProfileApi.deleteAccount();
      if (result['success'] == true) {
        await _sessionPolicy.beginAccountDeletionWindow();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Future<void>.delayed(const Duration(milliseconds: 150), () async {
            try {
              _isLoading = false;
              await logout();
            } finally {
              _sessionPolicy.endAccountDeletionWindow();
            }
          });
        });
        return result;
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
        'message': 'Error deleting account: ${e.toString()}',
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

    _mutateAuthState(() {
      _isLoading = true;
    });

    try {
      final result = await AuthProfileApi.updateUserProfile(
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
    final requestedUserId = _currentUser!.id;
    final offsetMinutes = DateTime.now().timeZoneOffset.inMinutes;
    AuthProfileApi.updateUserProfile(timezone: 'offset:$offsetMinutes')
        .then((result) {
      // Ignore stale responses after logout / account switch.
      if (_currentUser?.id != requestedUserId) return;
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
  }) async {
    if (_currentUser == null) {
      return {'success': false, 'message': 'No user logged in'};
    }
    try {
      final result = await AuthProfileApi.registerSubscription(
        store: store,
        purchaseToken: purchaseToken,
        productId: productId,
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
