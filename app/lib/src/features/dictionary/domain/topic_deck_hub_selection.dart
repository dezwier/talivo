import 'package:archipelago/src/features/shared/domain/topic.dart';

/// Exclusive All-or-one selection for the Cards hub topic strip.
class TopicDeckHubConstrainedSelection {
  final Set<int> topicIds;
  final bool showLemmasWithoutTopic;
  final bool isAll;

  const TopicDeckHubConstrainedSelection({
    required this.topicIds,
    required this.showLemmasWithoutTopic,
    required this.isAll,
  });
}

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

  /// Exclusive single-deck mode: exactly one hub tile, never All.
  static bool isExclusiveSingleSelection({
    required Set<int> selectedTopicIds,
    required Set<int> hubTopicIds,
  }) {
    if (hubTopicIds.isEmpty) return false;
    return selectedTopicIds.intersection(hubTopicIds).length == 1;
  }

  /// True when the hub should highlight All rather than an individual deck.
  ///
  /// The strip is exclusive: All, or exactly one deck. Zero, two, or every
  /// deck selected is All — never light up every tile except All.
  static bool isAllSelected({
    required Set<int> selectedTopicIds,
    required Set<int> hubTopicIds,
  }) {
    return !isExclusiveSingleSelection(
      selectedTopicIds: selectedTopicIds,
      hubTopicIds: hubTopicIds,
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

  /// Coerce filter state to All-or-one: a single hub deck, or every hub deck.
  static TopicDeckHubConstrainedSelection constrainedSelection({
    required Set<int> selectedTopicIds,
    required Set<int> hubTopicIds,
  }) {
    final selectedHub = selectedTopicIds.intersection(hubTopicIds);
    if (selectedHub.length == 1) {
      return TopicDeckHubConstrainedSelection(
        topicIds: selectedHub,
        showLemmasWithoutTopic: false,
        isAll: false,
      );
    }
    return TopicDeckHubConstrainedSelection(
      topicIds: Set<int>.from(hubTopicIds),
      showLemmasWithoutTopic: true,
      isAll: true,
    );
  }
}
