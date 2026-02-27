/// Type of heavy task that can produce a notification when done.
enum HeavyTaskType {
  cardCreated,
  cardEdited,
  generateLemmas,
  cardsDue,
  trophyAwarded,
}

/// A single task-completion notification shown in the app bar.
class NotificationItem {
  final String id;
  final HeavyTaskType type;
  final String title;
  final Map<String, dynamic>? payload;
  final bool read;
  final DateTime createdAt;

  const NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    this.payload,
    this.read = false,
    required this.createdAt,
  });

  NotificationItem copyWith({
    String? id,
    HeavyTaskType? type,
    String? title,
    Map<String, dynamic>? payload,
    bool? read,
    DateTime? createdAt,
  }) {
    return NotificationItem(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      payload: payload ?? this.payload,
      read: read ?? this.read,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      'title': title,
      'payload': payload,
      'read': read,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  static NotificationItem fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String?;
    HeavyTaskType type;
    try {
      type = HeavyTaskType.values.byName(typeStr ?? '');
    } catch (_) {
      type = HeavyTaskType.cardCreated; // legacy or unknown type (e.g. export)
    }
    return NotificationItem(
      id: json['id'] as String,
      type: type,
      title: json['title'] as String,
      payload: json['payload'] as Map<String, dynamic>?,
      read: json['read'] as bool? ?? false,
      createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
    );
  }
}
