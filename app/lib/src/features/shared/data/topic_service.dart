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
  final bool isCoOwner;
  final String shareStatus;
  final int? requestedByUserId;

  const SharedWithUser({
    required this.id,
    required this.username,
    this.fullName,
    this.imageUrl,
    this.isCoOwner = false,
    this.shareStatus = 'accepted',
    this.requestedByUserId,
  });

  factory SharedWithUser.fromJson(Map<String, dynamic> json) {
    return SharedWithUser(
      id: json['id'] as int,
      username: json['username'] as String,
      fullName: json['full_name'] as String?,
      imageUrl: json['image_url'] as String?,
      isCoOwner: json['is_co_owner'] as bool? ?? false,
      shareStatus: json['share_status'] as String? ?? 'accepted',
      requestedByUserId: json['requested_by_user_id'] as int?,
    );
  }
}

class TopicService {
  static final Map<String, Future<List<Topic>>> _getTopicsInFlight = {};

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

  /// Resolve a topic for notification taps.
  ///
  /// For recipients with a pending private share request, `/topics/{id}` may be
  /// inaccessible. In that case, fall back to paged `/topics/shared-with-me`
  /// and return the matching topic so the drawer can show approve/decline.
  static Future<Topic?> getTopicForNotification(int topicId) async {
    final directTopic = await getTopic(topicId);
    if (directTopic != null) return directTopic;

    const pageSize = 50;
    var offset = 0;
    while (true) {
      final page = await getSharedWithMePage(limit: pageSize, offset: offset);
      final topics = page['topics'] as List<Topic>? ?? const <Topic>[];
      for (final topic in topics) {
        if (topic.id == topicId) return topic;
      }
      final totalRaw = page['total'];
      final total = totalRaw is int ? totalRaw : topics.length;
      offset += topics.length;
      if (topics.isEmpty || offset >= total) break;
    }
    return null;
  }

  /// Get topics for a user, sorted by created_at descending (most recent first).
  /// The API uses authentication headers to identify the user, not query parameters.
  ///
  /// [onlyOwn] If true, only returns topics created by the current user (requires authentication).
  static Future<List<Topic>> getTopics({int? userId, bool onlyOwn = false}) {
    final key = '${userId ?? 0}|${onlyOwn ? 1 : 0}';
    final existing = _getTopicsInFlight[key];
    if (existing != null) return existing;
    final task = () async {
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
        return <Topic>[];
      } catch (e) {
        return <Topic>[];
      } finally {
        _getTopicsInFlight.remove(key);
      }
    }();
    _getTopicsInFlight[key] = task;
    return task;
  }

  /// Get a page of topics (for show-more pagination). Returns topics and total count.
  /// When [limit] is null, fetches all (same as getTopics) and total is the list length.
  static Future<Map<String, dynamic>> getTopicsPage({
    bool onlyOwn = false,
    int? limit,
    int offset = 0,
  }) async {
    try {
      final params = <String, String>{
        if (onlyOwn) 'only_own': 'true',
        if (limit != null) 'limit': limit.toString(),
        if (offset > 0) 'offset': offset.toString(),
      };
      final data = await ApiClient().get('/topics', queryParameters: params) as Map<String, dynamic>;
      final topicsList = data['topics'] as List<dynamic>;
      final topics = topicsList
          .map((topic) => Topic.fromJson(topic as Map<String, dynamic>))
          .toList();
      final totalRaw = data['total'];
      final total = totalRaw is int
          ? totalRaw
          : (totalRaw is num ? totalRaw.toInt() : topics.length);
      return {'topics': topics, 'total': total};
    } on ApiException {
      return {'topics': <Topic>[], 'total': 0};
    } catch (e) {
      return {'topics': <Topic>[], 'total': 0};
    }
  }

  /// Get a page of "Your topic islands": merged ordered stream (own public, shared-with-me, own private).
  /// Requires authentication. Returns topics and total count for incremental loading.
  static Future<Map<String, dynamic>> getYourTopicIslandsPage({
    required int limit,
    required int offset,
  }) async {
    try {
      final params = <String, String>{
        'limit': limit.toString(),
        if (offset > 0) 'offset': offset.toString(),
      };
      final data = await ApiClient().get('/topics/your-islands', queryParameters: params) as Map<String, dynamic>;
      final topicsList = data['topics'] as List<dynamic>;
      final topics = topicsList
          .map((topic) => Topic.fromJson(topic as Map<String, dynamic>))
          .toList();
      final totalRaw = data['total'];
      final total = totalRaw is int
          ? totalRaw
          : (totalRaw is num ? totalRaw.toInt() : topics.length);
      return {'topics': topics, 'total': total};
    } on ApiException {
      return {'topics': <Topic>[], 'total': 0};
    } catch (e) {
      return {'topics': <Topic>[], 'total': 0};
    }
  }

  /// Get a page of public-only topics (all public topics by any user).
  /// Ordered by followers desc then topic name asc. Returns topics and total for incremental loading.
  static Future<Map<String, dynamic>> getPublicTopicsPage({
    int? limit,
    int offset = 0,
    String? wordType,
  }) async {
    try {
      final params = <String, String>{
        'only_public': 'true',
        if (limit != null) 'limit': limit.toString(),
        if (offset > 0) 'offset': offset.toString(),
        if (wordType != null) 'word_type': wordType,
      };
      final data = await ApiClient().get('/topics', queryParameters: params) as Map<String, dynamic>;
      final topicsList = data['topics'] as List<dynamic>;
      final topics = topicsList
          .map((topic) => Topic.fromJson(topic as Map<String, dynamic>))
          .toList();
      final totalRaw = data['total'];
      final total = totalRaw is int
          ? totalRaw
          : (totalRaw is num ? totalRaw.toInt() : topics.length);
      return {'topics': topics, 'total': total};
    } on ApiException {
      return {'topics': <Topic>[], 'total': 0};
    } catch (e) {
      return {'topics': <Topic>[], 'total': 0};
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

  /// Get a page of topics that were shared with the current user. Returns topics and total count.
  static Future<Map<String, dynamic>> getSharedWithMePage({
    int? limit,
    int offset = 0,
  }) async {
    try {
      final params = <String, String>{
        if (limit != null) 'limit': limit.toString(),
        if (offset > 0) 'offset': offset.toString(),
      };
      final data = await ApiClient().get('/topics/shared-with-me', queryParameters: params) as Map<String, dynamic>;
      final topicsList = data['topics'] as List<dynamic>;
      final topics = topicsList
          .map((topic) => Topic.fromJson(topic as Map<String, dynamic>))
          .toList();
      final totalRaw = data['total'];
      final total = totalRaw is int
          ? totalRaw
          : (totalRaw is num ? totalRaw.toInt() : topics.length);
      return {'topics': topics, 'total': total};
    } on ApiException {
      return {'topics': <Topic>[], 'total': 0};
    } catch (e) {
      return {'topics': <Topic>[], 'total': 0};
    }
  }

  /// Get topic islands quota (owned_count, limit, remaining). For subscribers limit/remaining are null.
  static Future<Map<String, dynamic>> getTopicIslandsQuota() async {
    try {
      final data = await ApiClient().get('/topics/quota') as Map<String, dynamic>;
      final ownedCount = data['owned_count'] as int? ?? data['ownedCount'] as int? ?? 0;
      final limit = data['limit'] as int?;
      final remaining = data['remaining'] as int?;
      return {
        'success': true,
        'data': {
          'owned_count': ownedCount,
          'limit': limit,
          'remaining': remaining,
        },
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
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
  static Future<Map<String, dynamic>> deleteTopic(
    int topicId, {
    bool deleteCardsInTopic = false,
  }) async {
    try {
      final deleteCardsQuery = deleteCardsInTopic ? '?delete_cards=true' : '';
      await ApiClient().delete('/topics/$topicId$deleteCardsQuery');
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

  /// Stop having a private topic shared with the current user (recipient only).
  static Future<Map<String, dynamic>> leaveSharedTopic(int topicId) async {
    try {
      final data = await ApiClient().post('/topics/$topicId/leave-shared') as Map<String, dynamic>;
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
  static Future<Map<String, dynamic>> shareTopic(
    int topicId, {
    required int targetUserId,
    bool isCoOwner = false,
  }) async {
    try {
      final body = {
        'target_user_id': targetUserId,
        'is_co_owner': isCoOwner,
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

  static Future<Map<String, dynamic>> cancelShareRequest(int topicId, int userId) async {
    try {
      final data = await ApiClient().post('/topics/$topicId/share/$userId/cancel') as Map<String, dynamic>;
      return {'success': true, 'topic': Topic.fromJson(data)};
    } on ApiException catch (e) {
      return {'success': false, 'error': e.message};
    } catch (e) {
      return {'success': false, 'error': 'Network error: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> acceptShareRequest(int topicId) async {
    try {
      final data = await ApiClient().post('/topics/$topicId/share/accept') as Map<String, dynamic>;
      return {
        'success': true,
        'topic': Topic.fromJson(data['topic'] as Map<String, dynamic>),
        'is_co_owner': data['is_co_owner'] as bool? ?? false,
      };
    } on ApiException catch (e) {
      return {'success': false, 'error': e.message};
    } catch (e) {
      return {'success': false, 'error': 'Network error: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> declineShareRequest(int topicId) async {
    try {
      final data = await ApiClient().post('/topics/$topicId/share/decline') as Map<String, dynamic>;
      return {'success': true, 'topic': Topic.fromJson(data)};
    } on ApiException catch (e) {
      return {'success': false, 'error': e.message};
    } catch (e) {
      return {'success': false, 'error': 'Network error: ${e.toString()}'};
    }
  }
}

