import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_leaderboard_item.dart';

class UserRelationshipState {
  const UserRelationshipState({
    required this.targetUserId,
    required this.relationshipType,
    this.actionUserId,
  });

  final int targetUserId;
  final String relationshipType;
  final int? actionUserId;

  factory UserRelationshipState.fromJson(Map<String, dynamic> json) {
    return UserRelationshipState(
      targetUserId: (json['target_user_id'] as num).toInt(),
      relationshipType: json['relationship_type'] as String,
      actionUserId: (json['action_user_id'] as num?)?.toInt(),
    );
  }
}

class UserRelationshipService {
  UserRelationshipService._();

  static Future<UserRelationshipState> fetch(int targetUserId) async {
    final decoded = await ApiClient().get('/user-relationships/$targetUserId');
    return UserRelationshipState.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  static Future<UserRelationshipState> sendFriendRequest(int targetUserId) async {
    final decoded = await ApiClient().post(
      '/user-relationships/friend-request',
      body: {'target_user_id': targetUserId},
    );
    return UserRelationshipState.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  static Future<UserRelationshipState> blockUser(int targetUserId) async {
    final decoded = await ApiClient().post(
      '/user-relationships/block',
      body: {'target_user_id': targetUserId},
    );
    return UserRelationshipState.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  static Future<UserRelationshipState> unblockUser(int targetUserId) async {
    final decoded = await ApiClient().post(
      '/user-relationships/unblock',
      body: {'target_user_id': targetUserId},
    );
    return UserRelationshipState.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  static Future<Set<int>> fetchMyFriendIds() async {
    final decoded = await ApiClient().get('/user-relationships/friends/me');
    final list = (decoded as List<dynamic>).map((e) => (e as num).toInt()).toSet();
    return list;
  }

  static Future<Map<String, dynamic>> fetchMyFriendsList({
    int page = 1,
    int pageSize = 5,
    int? offset,
    int? limit,
  }) async {
    try {
      final queryParams = <String, String>{
        'page': page.toString(),
        'page_size': pageSize.toString(),
      };
      if (offset != null && limit != null) {
        queryParams['offset'] = offset.toString();
        queryParams['limit'] = limit.toString();
      }

      final data = await ApiClient().get(
        '/user-relationships/friends/me/list',
        queryParameters: queryParams,
      ) as Map<String, dynamic>;

      final entriesList = data['entries'] as List<dynamic>;
      final entries = entriesList
          .map((entryJson) => LeaderboardEntry.fromJson(entryJson as Map<String, dynamic>))
          .toList();

      return {
        'success': true,
        'entries': entries,
        'total': data['total'] as int? ?? 0,
        'page': data['page'] as int? ?? 1,
        'page_size': data['page_size'] as int? ?? pageSize,
        'total_pages': data['total_pages'] as int? ?? 0,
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

  static Future<UserRelationshipState> acceptFriendRequest(int targetUserId) async {
    final decoded = await ApiClient().post(
      '/user-relationships/friend-request/$targetUserId/accept',
    );
    return UserRelationshipState.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  static Future<UserRelationshipState> rejectFriendRequest(int targetUserId) async {
    final decoded = await ApiClient().post(
      '/user-relationships/friend-request/$targetUserId/reject',
    );
    return UserRelationshipState.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  static Future<UserRelationshipState> cancelFriendRequest(int targetUserId) async {
    final decoded = await ApiClient().post(
      '/user-relationships/friend-request/$targetUserId/cancel',
    );
    return UserRelationshipState.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  static Future<UserRelationshipState> removeFriend(int targetUserId) async {
    final decoded = await ApiClient().post(
      '/user-relationships/friend/$targetUserId/remove',
    );
    return UserRelationshipState.fromJson(Map<String, dynamic>.from(decoded as Map));
  }
}
