import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

/// Whether [icon] is already used by another topic in [userTopics].
/// [excludeTopicId] optionally excludes one topic (e.g. when editing).
bool topicIconAlreadyUsed(
  List<Topic> userTopics,
  String icon, {
  int? excludeTopicId,
}) {
  if (icon.trim().isEmpty) return false;
  final trimmed = icon.trim();
  return userTopics.any((t) {
    if (t.icon == null || t.icon!.trim().isEmpty) return false;
    if (excludeTopicId != null && t.id == excludeTopicId) return false;
    return t.icon!.trim() == trimmed;
  });
}

/// Error message for duplicate topic icon (icon shown first so the badge appears in front of the popup).
String duplicateTopicIconErrorMessage(String icon) {
  final badge = icon.trim().isNotEmpty ? icon.trim() : '?';
  return '$badge You already use this icon on another topic. Each topic must have a unique icon—please choose a different one.';
}

/// Minimal user info returned by GET /topics/{id}/shared-with.
class SharedWithUser {
  final int id;
  final String username;
  final String? fullName;
  final String? imageUrl;

  const SharedWithUser({
    required this.id,
    required this.username,
    this.fullName,
    this.imageUrl,
  });

  factory SharedWithUser.fromJson(Map<String, dynamic> json) {
    return SharedWithUser(
      id: json['id'] as int,
      username: json['username'] as String,
      fullName: json['full_name'] as String?,
      imageUrl: json['image_url'] as String?,
    );
  }
}

class TopicService {
  /// Get a single topic by ID. Returns null if not found or on error.
  static Future<Topic?> getTopic(int topicId) async {
    try {
      final data = await ApiClient().get('/topics/$topicId') as Map<String, dynamic>;
      return Topic.fromJson(data);
    } on ApiException {
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Get topics for a user, sorted by created_at descending (most recent first).
  /// The API uses authentication headers to identify the user, not query parameters.
  /// 
  /// [onlyOwn] If true, only returns topics created by the current user (requires authentication).
  static Future<List<Topic>> getTopics({int? userId, bool onlyOwn = false}) async {
    try {
      final data = await ApiClient().get(
        '/topics',
        queryParameters: onlyOwn ? {'only_own': 'true'} : {},
      ) as Map<String, dynamic>;
      final topicsList = data['topics'] as List<dynamic>;
      return topicsList
          .map((topic) => Topic.fromJson(topic as Map<String, dynamic>))
          .toList();
    } on ApiException {
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Get topics created by the current user that have been shared with other users.
  /// Requires authentication.
  static Future<List<Topic>> getSharedTopics() async {
    try {
      final data = await ApiClient().get('/topics/shared-by-me') as Map<String, dynamic>;
      final topicsList = data['topics'] as List<dynamic>;
      return topicsList
          .map((topic) => Topic.fromJson(topic as Map<String, dynamic>))
          .toList();
    } on ApiException {
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Create a topic or get existing one if it already exists.
  /// Returns a map with 'success' boolean and either 'topic' or 'error' message.
  static Future<Map<String, dynamic>> createTopic(String name, {required int userId, String? description, String? icon, String? visibility}) async {
    try {
      final body = {
        'name': name.trim(),
        'user_id': userId,
        if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
        if (icon != null && icon.trim().isNotEmpty) 'icon': icon.trim(),
        if (visibility != null) 'visibility': visibility,
      };
      
      final data = await ApiClient().post('/topics', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'topic': Topic.fromJson(data),
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'error': e.message,
      };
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
    try {
      final body = <String, dynamic>{};
      if (name != null) body['name'] = name.trim();
      if (description != null) body['description'] = description.trim().isNotEmpty ? description.trim() : null;
      if (icon != null) body['icon'] = icon.trim().isNotEmpty ? icon.trim() : null;
      if (visibility != null) body['visibility'] = visibility;
      
      final data = await ApiClient().put('/topics/$topicId', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'topic': Topic.fromJson(data),
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'error': e.message,
      };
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
    try {
      await ApiClient().delete('/topics/$topicId');
      return {
        'success': true,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'error': e.message,
      };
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
    try {
      final data = await ApiClient().post('/topics/$topicId/like') as Map<String, dynamic>;
      return {
        'success': true,
        'topic': Topic.fromJson(data),
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'error': e.message,
      };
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
    try {
      final data = await ApiClient().post('/topics/$topicId/subscribe') as Map<String, dynamic>;
      return {
        'success': true,
        'topic': Topic.fromJson(data),
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'error': e.message,
      };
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
    try {
      final body = {
        'target_user_id': targetUserId,
      };
      
      final data = await ApiClient().post('/topics/$topicId/share', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'topic': Topic.fromJson(data),
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'error': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Get list of users this topic is shared with. Requires topic owner.
  /// Returns empty list on error or when not shared with anyone.
  static Future<List<SharedWithUser>> getTopicSharedWith(int topicId) async {
    try {
      final data = await ApiClient().get('/topics/$topicId/shared-with') as Map<String, dynamic>;
      final usersList = data['users'] as List<dynamic>? ?? [];
      return usersList
          .map((u) => SharedWithUser.fromJson(u as Map<String, dynamic>))
          .toList();
    } on ApiException {
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Unshare a topic with a user. Only topic owner. Returns map with 'success' and 'topic' or 'error'.
  static Future<Map<String, dynamic>> unshareTopic(int topicId, int userId) async {
    try {
      final data = await ApiClient().delete('/topics/$topicId/share/$userId') as Map<String, dynamic>?;
      if (data != null) {
        return {
          'success': true,
          'topic': Topic.fromJson(data),
        };
      }
      return {'success': true};
    } on ApiException catch (e) {
      return {
        'success': false,
        'error': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'error': 'Network error: ${e.toString()}',
      };
    }
  }
}

