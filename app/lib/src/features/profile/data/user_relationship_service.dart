import 'package:archipelago/src/core/api/api_client.dart';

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
