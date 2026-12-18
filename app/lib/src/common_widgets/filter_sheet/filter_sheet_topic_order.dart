import 'package:archipelago/src/features/shared/domain/topic.dart';

/// Display groups used by the filter-sheet topic list (and Cards hub tiles),
/// in display order: word decks, personal decks, then the other public decks.
class FilterSheetTopicGroups {
  const FilterSheetTopicGroups({
    required this.wordDecks,
    required this.userNonPublic,
    required this.borrowedNonPublic,
    required this.otherPublic,
  });

  final List<Topic> wordDecks;
  final List<Topic> userNonPublic;
  final List<Topic> borrowedNonPublic;
  final List<Topic> otherPublic;

  List<Topic> get flattened => [
        ...wordDecks,
        ...userNonPublic,
        ...borrowedNonPublic,
        ...otherPublic,
      ];
}

/// Shared topic ordering: public word decks, then own private (shared islands
/// first), then borrowed private, then the other public decks; each by name.
/// Deck names in reading order, numbers by value: "B2.9 Vocab" before "B2.10 Vocab".
int compareTopicNames(String a, String b) {
  final digits = RegExp(r'\d+|\D+');
  final pa = digits.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final pb = digits.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final na = int.tryParse(pa[i]);
    final nb = int.tryParse(pb[i]);
    final c =
        (na != null && nb != null) ? na.compareTo(nb) : pa[i].compareTo(pb[i]);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

abstract final class FilterSheetTopicOrder {
  static final RegExp _packName =
      RegExp(r'^(A1|A2|B1|B2|C1|C2)\.\d+\s+Vocab$', caseSensitive: false);

  /// The level of a vocab pack deck ("A1.3 Vocab" -> "A1"), else null.
  static String? packLevel(Topic t) {
    final match = _packName.firstMatch(t.name.trim());
    return match?.group(1)?.toUpperCase();
  }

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
    return wordType == 'words' ? 0 : 1;
  }

  static void sortIslandDisplayOrder(List<Topic> list) {
    list.sort((a, b) {
      final ga = islandDisplayGroup(a);
      final gb = islandDisplayGroup(b);
      if (ga != gb) return ga.compareTo(gb);
      return compareTopicNames(a.name, b.name);
    });
  }

  static void sortPublicByWordTypeThenName(List<Topic> list) {
    list.sort((a, b) {
      final ga = publicWordTypeSortGroup(a);
      final gb = publicWordTypeSortGroup(b);
      if (ga != gb) return ga.compareTo(gb);
      return compareTopicNames(a.name, b.name);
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
    bool isWordDeck(Topic t) => publicWordTypeSortGroup(t) == 0;

    return FilterSheetTopicGroups(
      wordDecks: publicTopics.where(isWordDeck).toList(),
      userNonPublic: userNonPublic,
      borrowedNonPublic: borrowedNonPublic,
      otherPublic: publicTopics.where((t) => !isWordDeck(t)).toList(),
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
