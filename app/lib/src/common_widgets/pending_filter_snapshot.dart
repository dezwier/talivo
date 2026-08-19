/// Pending filter chip state for preview queries (filter sheet).
class PendingFilterSnapshot {
  const PendingFilterSnapshot({
    required this.topicIds,
    required this.showLemmasWithoutTopic,
    required this.learningStatus,
    required this.cardKinds,
  });

  final Set<int> topicIds;
  final bool showLemmasWithoutTopic;
  final Set<String> learningStatus;
  final Set<String> cardKinds;
}
