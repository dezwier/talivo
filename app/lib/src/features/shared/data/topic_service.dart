import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

class TopicService {
  /// Get topics for a user, sorted by created_at descending (most recent first).
  /// The API uses authentication headers to identify the user, not query parameters.
  /// 
  /// [onlyOwn] If true, only returns topics created by the current user (requires authentication).
  static Future<List<Topic>> getTopics({int? userId, bool onlyOwn = false}) async {
    final uri = Uri.parse('${ApiConfig.apiBaseUrl}/topics').replace(
      queryParameters: onlyOwn ? {'only_own': 'true'} : {},
    );
    
    try {
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final topicsList = data['topics'] as List<dynamic>;
        return topicsList
            .map((topic) => Topic.fromJson(topic as Map<String, dynamic>))
            .toList();
      } else {
        return [];
      }
    } catch (e) {
      return [];
    }
  }

  /// Get topics created by the current user that have been shared with other users.
  /// Requires authentication.
  static Future<List<Topic>> getSharedTopics() async {
    final uri = Uri.parse('${ApiConfig.apiBaseUrl}/topics/shared-by-me');
    
    try {
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.get(uri, headers: headers);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final topicsList = data['topics'] as List<dynamic>;
        return topicsList
            .map((topic) => Topic.fromJson(topic as Map<String, dynamic>))
            .toList();
      } else {
        return [];
      }
    } catch (e) {
      return [];
    }
  }

  /// Create a topic or get existing one if it already exists.
  /// Returns a map with 'success' boolean and either 'topic' or 'error' message.
  static Future<Map<String, dynamic>> createTopic(String name, {required int userId, String? description, String? icon, String? visibility}) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/topics');
    
    try {
      final body = {
        'name': name.trim(),
        'user_id': userId,
        if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
        if (icon != null && icon.trim().isNotEmpty) 'icon': icon.trim(),
        if (visibility != null) 'visibility': visibility,
      };
      
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'topic': Topic.fromJson(data),
        };
      } else {
        // Try to parse error message
        String errorMessage = 'Failed to create topic';
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorData['detail'] as String? ?? errorMessage;
        } catch (_) {
          errorMessage = 'Server returned status ${response.statusCode}';
        }
        return {
          'success': false,
          'error': errorMessage,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Update a topic.
  /// Returns a map with 'success' boolean and either 'topic' or 'error' message.
  static Future<Map<String, dynamic>> updateTopic(
    int topicId, {
    String? name,
    String? description,
    String? icon,
    String? visibility,
  }) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/topics/$topicId');
    
    try {
      final body = <String, dynamic>{};
      if (name != null) body['name'] = name.trim();
      if (description != null) body['description'] = description.trim().isNotEmpty ? description.trim() : null;
      if (icon != null) body['icon'] = icon.trim().isNotEmpty ? icon.trim() : null;
      if (visibility != null) body['visibility'] = visibility;
      
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.put(
        url,
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'topic': Topic.fromJson(data),
        };
      } else {
        // Try to parse error message
        String errorMessage = 'Failed to update topic';
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorData['detail'] as String? ?? errorMessage;
        } catch (_) {
          errorMessage = 'Server returned status ${response.statusCode}';
        }
        return {
          'success': false,
          'error': errorMessage,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Delete a topic.
  /// Returns a map with 'success' boolean and 'error' message if failed.
  static Future<Map<String, dynamic>> deleteTopic(int topicId) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/topics/$topicId');
    
    try {
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.delete(
        url,
        headers: headers,
      );

      if (response.statusCode == 204 || response.statusCode == 200) {
        return {
          'success': true,
        };
      } else {
        // Try to parse error message
        String errorMessage = 'Failed to delete topic';
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorData['detail'] as String? ?? errorMessage;
        } catch (_) {
          errorMessage = 'Server returned status ${response.statusCode}';
        }
        return {
          'success': false,
          'error': errorMessage,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Like or unlike a topic (toggle action).
  /// Returns a map with 'success' boolean and either 'topic' or 'error' message.
  static Future<Map<String, dynamic>> likeTopic(int topicId) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/topics/$topicId/like');
    
    try {
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'topic': Topic.fromJson(data),
        };
      } else {
        String errorMessage = 'Failed to like topic';
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorData['detail'] as String? ?? errorMessage;
        } catch (_) {
          errorMessage = 'Server returned status ${response.statusCode}';
        }
        return {
          'success': false,
          'error': errorMessage,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Subscribe or unsubscribe to a topic (toggle action).
  /// Returns a map with 'success' boolean and either 'topic' or 'error' message.
  static Future<Map<String, dynamic>> subscribeTopic(int topicId) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/topics/$topicId/subscribe');
    
    try {
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'topic': Topic.fromJson(data),
        };
      } else {
        String errorMessage = 'Failed to subscribe to topic';
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorData['detail'] as String? ?? errorMessage;
        } catch (_) {
          errorMessage = 'Server returned status ${response.statusCode}';
        }
        return {
          'success': false,
          'error': errorMessage,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Share a topic with a specific user (one-way action).
  /// Returns a map with 'success' boolean and either 'topic' or 'error' message.
  static Future<Map<String, dynamic>> shareTopic(int topicId, {required int targetUserId}) async {
    final url = Uri.parse('${ApiConfig.apiBaseUrl}/topics/$topicId/share');
    
    try {
      final body = {
        'target_user_id': targetUserId,
      };
      
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': true,
          'topic': Topic.fromJson(data),
        };
      } else {
        String errorMessage = 'Failed to share topic';
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          errorMessage = errorData['detail'] as String? ?? errorMessage;
        } catch (_) {
          errorMessage = 'Server returned status ${response.statusCode}';
        }
        return {
          'success': false,
          'error': errorMessage,
        };
      }
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }
}

