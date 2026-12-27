/// Pending filter chip state for preview queries (filter sheet).
class PendingFilterSnapshot {
  const PendingFilterSnapshot({
    required this.topicIds,
    required this.showLemmasWithoutTopic,
    required this.cardKinds,
    required this.wordTypes,
  });

  final Set<int> topicIds;
  final bool showLemmasWithoutTopic;
  final Set<String> cardKinds;
  final Set<String> wordTypes;
}
