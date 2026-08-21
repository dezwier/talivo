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

  /// True when the hub should highlight All rather than individual decks.
  ///
  /// A full hub-deck selection is All even if no-topic cards are off, so cold
  /// start (every deck id selected) does not light up every tile.
  static bool isAllSelected({
    required Set<int> selectedTopicIds,
    required Set<int> hubTopicIds,
  }) {
    if (hubTopicIds.isEmpty) return true;
    final selectedHub = selectedTopicIds.intersection(hubTopicIds);
    return ConceptFilterSheetPrefs.isFullTopicSelection(
      selectedHub,
      hubTopicIds,
    );
  }

  static Set<int> highlightedTopicIds({
    required Set<int> selectedTopicIds,
    required Set<int> hubTopicIds,
  }) {
    if (isAllSelected(
      selectedTopicIds: selectedTopicIds,
      hubTopicIds: hubTopicIds,
    )) {
      return const <int>{};
    }
    return selectedTopicIds.intersection(hubTopicIds);
  }
}
