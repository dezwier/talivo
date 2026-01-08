import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

class AuthService {
  static Future<Map<String, dynamic>> login(String username, String password) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/auth/login');
    
    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': username,
          'password': password,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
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
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Login failed',
        };
      }
    } catch (e) {
      String errorMessage = 'Network error: ${e.toString()}';
      
      // Provide more helpful error messages for common connection issues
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
    }
  }

  static Future<Map<String, dynamic>> register(
    String username,
    String email,
    String password,
    String nativeLanguage,
    String? learningLanguage,
  ) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/auth/register');
    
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
      
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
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
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Registration failed',
        };
      }
    } catch (e) {
      String errorMessage = 'Network error: ${e.toString()}';
      
      // Provide more helpful error messages for common connection issues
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
    }
  }

  static Future<Map<String, dynamic>> updateUserLanguages(
    int userId,
    String? langNative,
    String? langLearning,
  ) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/auth/update-languages');
    
    try {
      final body = <String, dynamic>{};
      if (langNative != null) {
        body['lang_native'] = langNative;
      }
      if (langLearning != null) {
        body['lang_learning'] = langLearning;
      }

      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.patch(
        url,
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'user': User.fromJson(data['user'] as Map<String, dynamic>),
          'message': data['message'] as String,
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Update failed',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> updateLeitnerConfig(
    int userId,
    int? maxBins,
    String? algorithm,
    int? intervalStartHours,
    double? intervalFactor,
  ) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/auth/update-leitner-config');
    
    try {
      final body = <String, dynamic>{};
      if (maxBins != null) {
        body['leitner_max_bins'] = maxBins;
      }
      if (algorithm != null) {
        body['leitner_algorithm'] = algorithm;
      }
      if (intervalStartHours != null) {
        body['leitner_interval_start'] = intervalStartHours;
      }
      if (intervalFactor != null) {
        body['leitner_interval_factor'] = intervalFactor;
      }

      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.patch(
        url,
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'user': User.fromJson(data['user'] as Map<String, dynamic>),
          'message': data['message'] as String,
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Update failed',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> uploadUserProfileImage(
    int userId,
    File imageFile,
  ) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/auth/upload-profile-image');
    
    try {
      final request = http.MultipartRequest('POST', url);
      request.files.add(
        await http.MultipartFile.fromPath('file', imageFile.path),
      );
      
      // Add auth token to headers
      final token = await TokenStorage.getToken();
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'user': User.fromJson(data['user'] as Map<String, dynamic>),
          'message': data['message'] as String? ?? 'Profile image uploaded successfully',
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Failed to upload profile image',
        };
      }
    } catch (e) {
      String errorMessage = 'Network error: ${e.toString()}';
      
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
    }
  }

  static Future<Map<String, dynamic>> updateDailyGoal(
    int userId,
    int dailyGoal,
  ) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/auth/update-daily-goal');
    
    try {
      final body = <String, dynamic>{
        'daily_goal': dailyGoal,
      };

      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.patch(
        url,
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'user': User.fromJson(data['user'] as Map<String, dynamic>),
          'message': data['message'] as String,
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Update failed',
        };
      }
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
  }) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/auth/update-profile');
    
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

      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.patch(
        url,
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'user': User.fromJson(data['user'] as Map<String, dynamic>),
          'message': data['message'] as String,
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Update failed',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> checkUsernameAvailability(String username) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/auth/check-username').replace(
      queryParameters: {'username': username},
    );
    
    try {
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.get(
        url,
        headers: headers,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'available': data['available'] as bool? ?? false,
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'available': false,
          'message': error['detail'] as String? ?? 'Check failed',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'available': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> deleteUserData(int userId) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/auth/delete-user-data');
    
    try {
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.delete(
        url,
        headers: headers,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'message': data['message'] as String? ?? 'User data deleted successfully',
          'exercises_deleted': data['exercises_deleted'] as int? ?? 0,
          'user_lemmas_deleted': data['user_lemmas_deleted'] as int? ?? 0,
          'lessons_deleted': data['lessons_deleted'] as int? ?? 0,
        };
      } else {
        final error = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': error['detail'] as String? ?? 'Failed to delete user data',
        };
      }
    } catch (e) {
      String errorMessage = 'Network error: ${e.toString()}';
      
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
    }
  }
}

