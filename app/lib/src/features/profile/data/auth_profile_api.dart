import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/data/auth_token_exchange.dart';

/// User profile mutations: languages, leitner config, daily goal, profile fields,
/// push prefs, subscription registration, username availability check, account/data deletion.
class AuthProfileApi {
  static Future<Map<String, dynamic>> updateUserLanguages(
    int userId,
    String? langNative,
    String? langLearning,
  ) async {
    try {
      final body = <String, dynamic>{};
      if (langNative != null) {
        body['lang_native'] = langNative;
      }
      if (langLearning != null) {
        body['lang_learning'] = langLearning;
      }

      final data = await ApiClient().patch('/auth/update-languages', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> updateLeitnerConfig(
    int userId,
    int? intervalStartHours,
  ) async {
    try {
      final body = <String, dynamic>{};
      if (intervalStartHours != null) {
        body['leitner_interval_start'] = intervalStartHours;
      }

      final data = await ApiClient().patch('/auth/update-leitner-config', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// [imageInput] can be a [File] (mobile/desktop) or ({List<int> bytes, String filename}) (e.g. web).
  static Future<Map<String, dynamic>> uploadUserProfileImage(
    dynamic imageInput,
  ) async {
    try {
      final data = await ApiClient().postMultipart(
        '/auth/upload-profile-image',
        files: {'file': imageInput},
      ) as Map<String, dynamic>;

      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String? ?? 'Profile image uploaded successfully',
      };
    } on NetworkException catch (e) {
      final errorMessage = authConnectivityMessage(e);
      return {
        'success': false,
        'message': errorMessage,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> updateDailyGoal(
    int userId,
    int dailyGoal,
  ) async {
    try {
      final data = await ApiClient().patch(
        '/auth/update-daily-goal',
        body: {'daily_goal': dailyGoal},
      ) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> updateUserProfile({
    int? userId,
    String? username,
    String? email,
    String? password,
    String? currentPassword,
    String? fullName,
    String? timezone,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (username != null) {
        body['username'] = username;
      }
      if (email != null) {
        body['email'] = email;
      }
      if (password != null) {
        body['password'] = password;
      }
      if (currentPassword != null) {
        body['current_password'] = currentPassword;
      }
      if (fullName != null) {
        body['full_name'] = fullName;
      }
      if (timezone != null) {
        body['timezone'] = timezone;
      }

      final data = await ApiClient().patch('/auth/update-profile', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> updatePushPreferences({
    bool? pushCardCreationEnabled,
    bool? pushCardsDueEnabled,
    bool? pushDailyReminderEnabled,
    bool? pushTrophyEnabled,
    bool? pushSharingEnabled,
    bool? pushFriendRequestsEnabled,
    int? dailyReminderMinutes,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (pushCardCreationEnabled != null) body['push_card_creation_enabled'] = pushCardCreationEnabled;
      if (pushCardsDueEnabled != null) body['push_cards_due_enabled'] = pushCardsDueEnabled;
      if (pushDailyReminderEnabled != null) body['push_daily_reminder_enabled'] = pushDailyReminderEnabled;
      if (pushTrophyEnabled != null) body['push_trophy_enabled'] = pushTrophyEnabled;
      if (pushSharingEnabled != null) body['push_sharing_enabled'] = pushSharingEnabled;
      if (pushFriendRequestsEnabled != null) body['push_friend_requests_enabled'] = pushFriendRequestsEnabled;
      if (dailyReminderMinutes != null) body['daily_reminder_minutes'] = dailyReminderMinutes;
      final data = await ApiClient().patch('/auth/push-preferences', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String? ?? 'Push preferences updated',
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  /// Register a store subscription (e.g. after Google Play purchase). Returns updated user on success.
  static Future<Map<String, dynamic>> registerSubscription({
    required String store,
    required String purchaseToken,
    String productId = 'premium',
    bool isRestore = false,
  }) async {
    try {
      final data = await ApiClient().post(
        '/auth/subscription',
        body: {
          'store': store,
          'purchase_token': purchaseToken,
          'product_id': productId,
          'is_restore': isRestore,
        },
      ) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String? ?? 'Subscription registered',
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> checkUsernameAvailability(String username) async {
    try {
      final data = await ApiClient().get(
        '/auth/check-username',
        queryParameters: {'username': username},
      ) as Map<String, dynamic>;
      return {
        'success': true,
        'available': data['available'] as bool? ?? false,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'available': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'available': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> deleteUserData(int userId) async {
    try {
      final data = await ApiClient().delete('/auth/delete-user-data') as Map<String, dynamic>?;
      if (data != null) {
        return {
          'success': true,
          'message': data['message'] as String? ?? 'User data deleted successfully',
          'exercises_deleted': data['exercises_deleted'] as int? ?? 0,
          'user_lemma_scripts_deleted':
              data['user_lemma_scripts_deleted'] as int? ??
              data['user_lemmas_deleted'] as int? ??
              0,
          'user_lemmas_deleted':
              data['user_lemma_scripts_deleted'] as int? ??
              data['user_lemmas_deleted'] as int? ??
              0,
          'lessons_deleted': data['lessons_deleted'] as int? ?? 0,
        };
      } else {
        return {
          'success': true,
          'message': 'User data deleted successfully',
          'exercises_deleted': 0,
          'user_lemma_scripts_deleted': 0,
          'user_lemmas_deleted': 0,
          'lessons_deleted': 0,
        };
      }
    } on NetworkException catch (e) {
      final errorMessage = authConnectivityMessage(e);
      return {
        'success': false,
        'message': errorMessage,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Delete all user data but keep the account. Returns success/error map.
  /// On success the server returns 204 (no body).
  static Future<Map<String, dynamic>> deleteAllDataKeepAccount() async {
    try {
      await ApiClient().delete('/auth/all-data');
      return {'success': true};
    } on NetworkException catch (e) {
      final errorMessage = authConnectivityMessage(e);
      return {
        'success': false,
        'message': errorMessage,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Permanently delete the current user's account and all their data. Returns success/error map.
  /// On success the server returns 204 (no body).
  static Future<Map<String, dynamic>> deleteAccount() async {
    try {
      await ApiClient().delete('/auth/account');
      return {'success': true};
    } on NetworkException catch (e) {
      final errorMessage = authConnectivityMessage(e);
      return {
        'success': false,
        'message': errorMessage,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }
}
