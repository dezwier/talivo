import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';

class Topic {
  final int id;
  final String name;
  final String? description;
  final String? icon;
  final int createdByUserId;
  final String? createdByUsername;
  /// Full creator user when provided by API (same as leaderboard entries); used to open profile drawer.
  final User? createdByUser;
  final String visibility; // 'public' or 'private'
  /// Deck kind: 'words' or 'sentences'.
  final String wordType;
  final int likedCount;
  final int subscribedCount;
  /// Number of users with [UserTopic.shared] for this topic (recipients).
  final int sharedWithUsersCount;
  final bool? userLiked;
  final bool? userSubscribed;
  final bool? userShared;
  /// True when the current user has [UserTopic.owner] for this topic (primary or co-owner).
  final bool? userTopicOwner;
  final String? userShareStatus;
  /// Matches backend: min(owner user ids) == current user and user has owner row.
  final bool? userIsFirstTopicOwner;
  /// A premium vocab pack the current user cannot follow or learn: a preview only.
  final bool locked;
  final DateTime? createdAt;

  Topic({
    required this.id,
    required this.name,
    this.description,
    this.icon,
    required this.createdByUserId,
    this.createdByUsername,
    this.createdByUser,
    this.visibility = 'private',
    this.wordType = 'sentences',
    this.likedCount = 0,
    this.subscribedCount = 0,
    this.sharedWithUsersCount = 0,
    this.userLiked,
    this.userSubscribed,
    this.userShared,
    this.userTopicOwner,
    this.userShareStatus,
    this.userIsFirstTopicOwner,
    this.locked = false,
    this.createdAt,
  });

  /// Whether the deck is one of Words or of Phrases.
  CardKind get kind => CardKind.fromApi(wordType);

  bool get isWordsDeck => kind == CardKind.words;

  static final _packName = RegExp(r'^[ABC][12]\.\d+ Vocab$');

  /// The code of a vocab pack: ``A1.3`` of ``A1.3 Vocab``; null for another topic.
  String? get packCode => _packName.hasMatch(name) ? name.split(' ').first : null;

  /// A vocab pack (``A1.3 Vocab``): its words have a number, their place in the pack.
  bool get isVocabPack =>
      isWordsDeck && visibility == 'public' && _packName.hasMatch(name.trim());

  static final _levelName = RegExp(r'^([ABC][12](\.\d+)?\s+Vocab$|Vocab\s+[ABC][12]\s+-)', caseSensitive: false);

  /// A public words deck with a level name, vocab packs included: it cannot change subject.
  bool get isLevelDeck => isWordsDeck && visibility == 'public' && _levelName.hasMatch(name.trim());

  /// The order a list of this topic's cards asks the API for. Course order ('pack') gives a
  /// pack's words by their number and sentences by their date, old to new (the undated
  /// last); a user's own word deck stays alphabetical.
  String get cardsSortBy =>
      isVocabPack || !isWordsDeck ? 'pack' : 'alphabetical';

  factory Topic.fromJson(Map<String, dynamic> json) {
    final createdByUserJson = json['created_by_user'] as Map<String, dynamic>?;
    return Topic(
      id: json['id'] as int,
      name: json['name'] as String,
      description: json['description'] as String?,
      icon: json['icon'] as String?,
      createdByUserId: json['created_by_user_id'] as int,
      createdByUsername: json['created_by_username'] as String?,
      createdByUser: createdByUserJson != null ? User.fromJson(createdByUserJson) : null,
      visibility: json['visibility'] as String? ?? 'private',
      wordType: json['word_type'] as String? ??
          ((json['name'] as String?) != null &&
                  _looksLikeWordsVocabTopicName(json['name'] as String)
              ? 'words'
              : 'sentences'),
      likedCount: json['liked_count'] as int? ?? 0,
      subscribedCount: json['subscribed_count'] as int? ?? 0,
      sharedWithUsersCount: json['shared_with_users_count'] as int? ?? 0,
      userLiked: json['user_liked'] as bool?,
      userSubscribed: json['user_subscribed'] as bool?,
      userShared: json['user_shared'] as bool?,
      userTopicOwner: json['user_topic_owner'] as bool?,
      userShareStatus: json['user_share_status'] as String?,
      userIsFirstTopicOwner: json['user_is_first_topic_owner'] as bool?,
      locked: json['locked'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'description': description,
      'icon': icon,
      'created_by_user_id': createdByUserId,
      'created_by_username': createdByUsername,
      'created_by_user': createdByUser?.toJson(),
      'visibility': visibility,
      'word_type': wordType,
      'liked_count': likedCount,
      'subscribed_count': subscribedCount,
      'shared_with_users_count': sharedWithUsersCount,
      'user_liked': userLiked,
      'user_subscribed': userSubscribed,
      'user_shared': userShared,
      'user_topic_owner': userTopicOwner,
      'user_share_status': userShareStatus,
      'user_is_first_topic_owner': userIsFirstTopicOwner,
      'locked': locked,
      'created_at': createdAt?.toIso8601String(),
    };
  }
}

/// The decks of [kind] among [topics], in their order.
List<Topic> topicsOfKind(List<Topic> topics, CardKind kind) =>
    [for (final topic in topics) if (topic.kind == kind) topic];

bool _looksLikeWordsVocabTopicName(String name) {
  final trimmed = name.trim();
  return trimmed.startsWith('Vocab') || trimmed.endsWith(' Vocab');
}

