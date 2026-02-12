/// Server-backed user notification (e.g. topic followed, topic shared).
class UserNotificationItem {
  final int id;
  final String type; // 'topic_followed' | 'topic_shared'
  final int topicId;
  final String topicName;
  final int actorUserId;
  final String actorUsername;
  final bool read;
  final DateTime createdAt;

  const UserNotificationItem({
    required this.id,
    required this.type,
    required this.topicId,
    required this.topicName,
    required this.actorUserId,
    required this.actorUsername,
    required this.read,
    required this.createdAt,
  });

  factory UserNotificationItem.fromJson(Map<String, dynamic> json) {
    final createdAt = _parseUtcThenLocal(json['created_at'] as String);
    return UserNotificationItem(
      id: json['id'] as int,
      type: json['type'] as String,
      topicId: json['topic_id'] as int,
      topicName: json['topic_name'] as String? ?? '',
      actorUserId: json['actor_user_id'] as int,
      actorUsername: json['actor_username'] as String? ?? '',
      read: json['read'] as bool? ?? false,
      createdAt: createdAt,
    );
  }

  /// Server sends naive UTC (no 'Z' suffix). Parse as UTC then convert to local for display.
  static DateTime _parseUtcThenLocal(String s) {
    final hasTz = s.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(s);
    final dt = hasTz ? DateTime.parse(s) : DateTime.parse('${s}Z');
    return dt.toLocal();
  }
}
