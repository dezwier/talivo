import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

/// Exclusive All-or-one selection for the Cards hub topic strip.
abstract final class TopicDeckHubSelection {
  /// Own, co-owned, shared-with-me, or followed decks. Excludes unfollowed public catalogs.
  static bool isPersonalHubTopic(Topic topic, int? userId) {
    if (userId == null) return false;
    if (topic.userTopicOwner == true) return true;
    if (topic.createdByUserId == userId) return true;
    if (topic.userShared == true) return true;
    if (topic.userSubscribed == true) return true;
    return false;
  }

  static List<Topic> personalHubTopics(List<Topic> topics, int? userId) {
    return topics.where((t) => isPersonalHubTopic(t, userId)).toList();
  }

  static bool isAllSelected({
    required Set<int> selectedTopicIds,
    required Set<int> hubTopicIds,
    required bool showLemmasWithoutTopic,
  }) {
    if (hubTopicIds.isEmpty) return true;
    final selectedHub = selectedTopicIds.intersection(hubTopicIds);
    return showLemmasWithoutTopic &&
        ConceptFilterSheetPrefs.isFullTopicSelection(
          selectedHub,
          hubTopicIds,
        );
  }

  static Set<int> highlightedTopicIds({
    required Set<int> selectedTopicIds,
    required Set<int> hubTopicIds,
    required bool showLemmasWithoutTopic,
  }) {
    if (isAllSelected(
      selectedTopicIds: selectedTopicIds,
      hubTopicIds: hubTopicIds,
      showLemmasWithoutTopic: showLemmasWithoutTopic,
    )) {
      return const <int>{};
    }
    return selectedTopicIds.intersection(hubTopicIds);
  }
}
