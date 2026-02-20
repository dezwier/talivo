import 'dart:io';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

class AuthService {
  static Future<Map<String, dynamic>> login(String username, String password) async {
    try {
      final data = await ApiClient().post(
        '/auth/login',
        body: {
          'username': username,
          'password': password,
        },
        skipAuth: true, // Don't add auth token for login
      ) as Map<String, dynamic>;
      
      // Store JWT token
      final accessToken = data['access_token'] as String?;
      if (accessToken != null) {
        await TokenStorage.saveToken(accessToken);
        // Debug: verify token was saved
        final savedToken = await TokenStorage.getToken();
        print('DEBUG: Token saved successfully (length: ${savedToken?.length ?? 0})');
      } else {
        print('DEBUG: No access_token in login response');
      }
      
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
        'access_token': accessToken,
      };
    } on NetworkException catch (e) {
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') || 
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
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

  static Future<Map<String, dynamic>> register(
    String username,
    String email,
    String password,
    String nativeLanguage,
    String? learningLanguage,
  ) async {
    try {
      final body = {
        'username': username,
        'email': email,
        'password': password,
        'native_language': nativeLanguage,
      };
      if (learningLanguage != null && learningLanguage.isNotEmpty) {
        body['learning_language'] = learningLanguage;
      }
      
      final data = await ApiClient().post(
        '/auth/register',
        body: body,
        skipAuth: true, // Don't add auth token for register
      ) as Map<String, dynamic>;
      
      // Store JWT token
      final accessToken = data['access_token'] as String?;
      if (accessToken != null) {
        await TokenStorage.saveToken(accessToken);
      }
      
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
        'access_token': accessToken,
      };
    } on NetworkException catch (e) {
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') || 
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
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

  static Future<Map<String, dynamic>> loginWithGoogle(
    String idToken, {
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    try {
      final body = <String, dynamic>{'id_token': idToken};
      if (nativeLanguage != null && nativeLanguage.isNotEmpty) {
        body['native_language'] = nativeLanguage;
      }
      if (learningLanguage != null && learningLanguage.isNotEmpty) {
        body['learning_language'] = learningLanguage;
      }
      if (loginOnly) {
        body['login_only'] = true;
      }
      final data = await ApiClient().post(
        '/auth/google',
        body: body,
        skipAuth: true,
      ) as Map<String, dynamic>;
      final accessToken = data['access_token'] as String?;
      if (accessToken != null) {
        await TokenStorage.saveToken(accessToken);
      }
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
        'access_token': accessToken,
      };
    } on ApiException catch (e) {
      final code = e.originalError is Map<String, dynamic>
          ? (e.originalError as Map<String, dynamic>)['code'] as String?
          : null;
      return {'success': false, 'message': e.message, 'code': code};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> loginWithApple({
    required String idToken,
    String? email,
    String? fullName,
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    try {
      final body = <String, dynamic>{'id_token': idToken};
      if (email != null) body['email'] = email;
      if (fullName != null) body['full_name'] = fullName;
      if (nativeLanguage != null && nativeLanguage.isNotEmpty) {
        body['native_language'] = nativeLanguage;
      }
      if (learningLanguage != null && learningLanguage.isNotEmpty) {
        body['learning_language'] = learningLanguage;
      }
      if (loginOnly) {
        body['login_only'] = true;
      }
      final data = await ApiClient().post(
        '/auth/apple',
        body: body,
        skipAuth: true,
      ) as Map<String, dynamic>;
      final accessToken = data['access_token'] as String?;
      if (accessToken != null) {
        await TokenStorage.saveToken(accessToken);
      }
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
        'access_token': accessToken,
      };
    } on ApiException catch (e) {
      final code = e.originalError is Map<String, dynamic>
          ? (e.originalError as Map<String, dynamic>)['code'] as String?
          : null;
      return {'success': false, 'message': e.message, 'code': code};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> getLinkedAccounts() async {
    try {
      final data = await ApiClient().get('/auth/linked-accounts') as Map<String, dynamic>;
      final list = data['providers'] as List<dynamic>?;
      return {
        'success': true,
        'providers': list?.cast<String>() ?? <String>[],
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message, 'providers': <String>[]};
    } catch (e) {
      return {'success': false, 'message': e.toString(), 'providers': <String>[]};
    }
  }

  static Future<Map<String, dynamic>> linkGoogle(String idToken) async {
    try {
      final data = await ApiClient().post(
        '/auth/link/google',
        body: {'id_token': idToken},
      ) as Map<String, dynamic>;
      final list = data['providers'] as List<dynamic>?;
      return {
        'success': true,
        'message': data['message'] as String? ?? 'Google account linked',
        'providers': list?.cast<String>() ?? <String>[],
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> linkApple({
    required String idToken,
    String? email,
    String? fullName,
  }) async {
    try {
      final body = <String, dynamic>{'id_token': idToken};
      if (email != null) body['email'] = email;
      if (fullName != null) body['full_name'] = fullName;
      final data = await ApiClient().post(
        '/auth/link/apple',
        body: body,
      ) as Map<String, dynamic>;
      final list = data['providers'] as List<dynamic>?;
      return {
        'success': true,
        'message': data['message'] as String? ?? 'Apple account linked',
        'providers': list?.cast<String>() ?? <String>[],
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> unlinkProvider(String provider) async {
    try {
      final data = await ApiClient().delete('/auth/link/$provider') as Map<String, dynamic>?;
      final list = data?['providers'] as List<dynamic>?;
      return {
        'success': true,
        'message': data?['message'] as String? ?? 'Provider unlinked',
        'providers': list?.cast<String>() ?? <String>[],
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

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
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') || 
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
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
          'user_lemmas_deleted': data['user_lemmas_deleted'] as int? ?? 0,
          'lessons_deleted': data['lessons_deleted'] as int? ?? 0,
        };
      } else {
        return {
          'success': true,
          'message': 'User data deleted successfully',
          'exercises_deleted': 0,
          'user_lemmas_deleted': 0,
          'lessons_deleted': 0,
        };
      }
    } on NetworkException catch (e) {
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') || 
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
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
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') ||
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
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
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') ||
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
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

