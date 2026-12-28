import 'package:lfd_notifications/inbox.dart';

/// Server-backed user notification (topic_followed, topic_shared, cards_due, card_ready, card_edit, batch_ready, trophy_awarded).
class UserNotificationItem implements InboxEntry {
  @override
  final int id;
  final String type; // 'topic_followed' | 'topic_shared' | 'cards_due' | 'card_ready' | 'card_edit' | 'batch_ready' | 'trophy_awarded'
  final int? topicId;
  final String topicName;
  final int? actorUserId;
  final String actorUsername;
  final String title;
  final String body;
  final int? conceptId;  // For card_ready, card_edit
  final String conceptTerm;  // For card_ready, card_edit display
  final int? batchCount;  // For batch_ready
  final int? trophyId;  // For trophy_awarded
  final String? trophyCategory;  // write | learn | graduate
  final String? trophySubject;  // symbols | words | rules
  final String? trophyPeriodType;  // week | month | year
  final String? trophyLanguageCode;  // null = all languages
  final String? trophyPeriodStart;  // ISO date
  final String? flashcardExportId;  // For flashcard_export_ready/failed (batchCount: its cards)
  final int? dueWordsCount;  // For cards_due: the word cards due when it was loaded
  final int? dueSentencesCount;  // For cards_due: the sentence cards
  @override
  final bool read;
  final DateTime createdAt;

  const UserNotificationItem({
    required this.id,
    required this.type,
    this.topicId,
    this.topicName = '',
    this.actorUserId,
    this.actorUsername = '',
    this.title = '',
    this.body = '',
    this.conceptId,
    this.conceptTerm = '',
    this.batchCount,
    this.trophyId,
    this.trophyCategory,
    this.trophySubject,
    this.trophyPeriodType,
    this.trophyLanguageCode,
    this.trophyPeriodStart,
    this.flashcardExportId,
    this.dueWordsCount,
    this.dueSentencesCount,
    required this.read,
    required this.createdAt,
  });

  bool get isCardsDue => type == 'cards_due';
  bool get isCardReady => type == 'card_ready';
  bool get isCardEdit => type == 'card_edit';
  bool get isCardRelated => isCardReady || isCardEdit;
  bool get isBatchReady => type == 'batch_ready';
  bool get isTrophyAwarded => type == 'trophy_awarded';
  bool get isFlashcardExportReady => type == 'flashcard_export_ready';
  bool get isFlashcardExportFailed => type == 'flashcard_export_failed';
  bool get isFlashcardExport => isFlashcardExportReady || isFlashcardExportFailed;
  bool get isTopicShareRequestReceived => type == 'topic_share_request_received';
  bool get isTopicShareRequestAccepted => type == 'topic_share_request_accepted';
  bool get isTopicShareRequestDeclined => type == 'topic_share_request_declined';
  bool get isTopicShareRequestCancelled => type == 'topic_share_request_cancelled';
  bool get isTopicShareRequestRoleCoOwner => type == 'topic_share_request_role_co_owner';
  bool get isTopicShareRequestRoleViewer => type == 'topic_share_request_role_viewer';
  bool get isFriendRequestReceived => type == 'friend_request_received';
  bool get isFriendRequestAccepted => type == 'friend_request_accepted';
  bool get isFriendRequestRelated => isFriendRequestReceived || isFriendRequestAccepted;
  bool get isTopicShareRelated =>
      isTopicShareRequestReceived ||
      isTopicShareRequestAccepted ||
      isTopicShareRequestDeclined ||
      isTopicShareRequestCancelled ||
      isTopicShareRequestRoleCoOwner ||
      isTopicShareRequestRoleViewer;

  /// A copy marked read.
  UserNotificationItem markedRead() => UserNotificationItem.fromJson({...toJson(), 'read': true});

  /// Serialize for local disk cache (same shape as API).
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type,
      'topic_id': topicId,
      'topic_name': topicName,
      'actor_user_id': actorUserId,
      'actor_username': actorUsername,
      'title': title,
      'body': body,
      'concept_id': conceptId,
      'concept_term': conceptTerm,
      'batch_count': batchCount,
      'trophy_id': trophyId,
      'trophy_category': trophyCategory,
      'trophy_subject': trophySubject,
      'trophy_period_type': trophyPeriodType,
      'trophy_language_code': trophyLanguageCode,
      'trophy_period_start': trophyPeriodStart,
      'flashcard_export_id': flashcardExportId,
      'due_words_count': dueWordsCount,
      'due_sentences_count': dueSentencesCount,
      'read': read,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  factory UserNotificationItem.fromJson(Map<String, dynamic> json) {
    final createdAt = _parseUtcThenLocal(json['created_at'] as String);
    return UserNotificationItem(
      id: json['id'] as int,
      type: json['type'] as String,
      topicId: json['topic_id'] as int?,
      topicName: json['topic_name'] as String? ?? '',
      actorUserId: json['actor_user_id'] as int?,
      actorUsername: json['actor_username'] as String? ?? '',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      conceptId: json['concept_id'] as int?,
      conceptTerm: json['concept_term'] as String? ?? '',
      batchCount: json['batch_count'] as int?,
      trophyId: json['trophy_id'] as int?,
      trophyCategory: json['trophy_category'] as String?,
      trophySubject: json['trophy_subject'] as String?,
      trophyPeriodType: json['trophy_period_type'] as String?,
      trophyLanguageCode: json['trophy_language_code'] as String?,
      trophyPeriodStart: json['trophy_period_start'] as String?,
      flashcardExportId: json['flashcard_export_id'] as String?,
      dueWordsCount: json['due_words_count'] as int?,
      dueSentencesCount: json['due_sentences_count'] as int?,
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
