import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';

/// Talivo's own profile settings: languages, leitner config, daily goal, push prefs,
/// subscription registration. Username, name, photo and deletion are the shared
/// account calls (lfd_account `AccountApi`, in app_session.dart).
class AuthProfileApi {
  /// Throws a [NetworkException] when the API cannot be reached; what it refuses or fails on comes
  /// back with its `statusCode`.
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
    } on NetworkException {
      rethrow;
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
        'statusCode': e.statusCode,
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
}
