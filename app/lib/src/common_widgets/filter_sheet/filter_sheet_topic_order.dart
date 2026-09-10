import 'package:archipelago/src/features/shared/domain/topic.dart';

/// Display groups used by the filter-sheet topic list (and Cards hub tiles).
class FilterSheetTopicGroups {
  const FilterSheetTopicGroups({
    required this.userNonPublic,
    required this.borrowedNonPublic,
    required this.publicTopics,
  });

  final List<Topic> userNonPublic;
  final List<Topic> borrowedNonPublic;
  final List<Topic> publicTopics;

  List<Topic> get flattened => [
        ...userNonPublic,
        ...borrowedNonPublic,
        ...publicTopics,
      ];
}

/// Shared topic ordering: own private (shared islands first), then borrowed
/// private, then public (word-type then name).
abstract final class FilterSheetTopicOrder {
  static bool isPublicTopic(Topic t) => t.visibility == 'public';

  static int islandDisplayGroup(Topic t) {
    if (t.sharedWithUsersCount > 0) return 0;
    return 1;
  }

  static int publicWordTypeSortGroup(Topic t) {
    final wordType = t.wordType.isNotEmpty
        ? t.wordType
        : (t.name.startsWith('Vocab') || t.name.trim().endsWith(' Vocab')
            ? 'words'
            : 'sentences');
    return wordType == 'words' ? 1 : 0;
  }

  static void sortIslandDisplayOrder(List<Topic> list) {
    list.sort((a, b) {
      final ga = islandDisplayGroup(a);
      final gb = islandDisplayGroup(b);
      if (ga != gb) return ga.compareTo(gb);
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  static void sortPublicByWordTypeThenName(List<Topic> list) {
    list.sort((a, b) {
      final ga = publicWordTypeSortGroup(a);
      final gb = publicWordTypeSortGroup(b);
      if (ga != gb) return ga.compareTo(gb);
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  }

  static List<Topic> dedupeById(List<Topic> topics) {
    final seen = <int>{};
    final out = <Topic>[];
    for (final t in topics) {
      if (seen.add(t.id)) out.add(t);
    }
    return out;
  }

  static FilterSheetTopicGroups grouped(
    List<Topic> topics, {
    required int? userId,
  }) {
    final deduped = dedupeById(topics);
    final userTopics = deduped.where((topic) {
      if (userId == null) return false;
      return topic.createdByUserId == userId || topic.userTopicOwner == true;
    }).toList();
    final userNonPublic = userTopics.where((t) => !isPublicTopic(t)).toList();
    sortIslandDisplayOrder(userNonPublic);

    final borrowedTopics = deduped.where((topic) {
      if (userId == null) return false;
      if (topic.userTopicOwner == true) return false;
      return topic.createdByUserId != userId &&
          (topic.userSubscribed == true || topic.userShared == true);
    }).toList();
    final borrowedNonPublic =
        borrowedTopics.where((t) => !isPublicTopic(t)).toList();
    sortIslandDisplayOrder(borrowedNonPublic);

    final publicTopics = [
      ...userTopics.where(isPublicTopic),
      ...borrowedTopics.where(isPublicTopic),
    ];
    sortPublicByWordTypeThenName(publicTopics);

    return FilterSheetTopicGroups(
      userNonPublic: userNonPublic,
      borrowedNonPublic: borrowedNonPublic,
      publicTopics: publicTopics,
    );
  }

  static List<Topic> flattened(
    List<Topic> topics, {
    required int? userId,
  }) {
    return grouped(topics, userId: userId).flattened;
  }

  /// Topic ids shown in the filter-sheet list (own / shared / followed).
  static Set<int> visibleFilterTopicIds(
    List<Topic> topics, {
    required int? userId,
  }) {
    return flattened(topics, userId: userId).map((t) => t.id).toSet();
  }
}
