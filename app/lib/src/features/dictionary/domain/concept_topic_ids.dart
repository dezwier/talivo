/// Topic deck ids from concept chrome/API topic maps (`id`, `name`, `icon`).
Set<int> topicIdsFromConceptTopicMaps(List<Map<String, dynamic>> topics) {
  final ids = <int>{};
  for (final topic in topics) {
    final id = topic['id'];
    if (id is int && id > 0) {
      ids.add(id);
    }
  }
  return ids;
}
