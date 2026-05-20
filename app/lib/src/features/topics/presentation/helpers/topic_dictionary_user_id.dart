import 'package:archipelago/src/features/shared/domain/topic.dart';

/// User id passed to dictionary/topic-count APIs for a topic (matches [TopicDrawer]).
int? userIdForTopicDictionary(Topic topic, int? currentUserId) {
  if (currentUserId == null) return null;
  final isPendingSharePreview = topic.visibility == 'private' &&
      topic.userShareStatus == 'pending';
  if (topic.visibility == 'public' || isPendingSharePreview) {
    return topic.createdByUserId > 0 ? topic.createdByUserId : currentUserId;
  }
  return currentUserId;
}

/// (topicId, userId) pairs for filter-sheet [/dictionary/topic-counts].
/// Uses the logged-in user so counts match cards visible when that filter is applied.
List<MapEntry<int, int?>> topicUserPairsForDictionaryCounts(
  List<Topic> topics,
  int? currentUserId,
) {
  return topics.map((topic) => MapEntry(topic.id, currentUserId)).toList();
}
