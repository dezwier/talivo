/// Interface for filter state that can be used with the generic filter sheet
abstract class FilterState {
  Set<int> get selectedTopicIds;
  bool get showLemmasWithoutTopic;
  Set<String> get selectedLearningStatus; // Values: "new", "due", "practiced", "graduated"
}

/// Callback interface for applying filter changes
typedef FilterUpdateCallback = void Function({
  Set<int>? topicIds,
  bool? showLemmasWithoutTopic,
  Set<String>? learningStatus,
});
