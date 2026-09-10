/// Interface for filter state that can be used with the generic filter sheet
abstract class FilterState {
  Set<int> get selectedTopicIds;
  bool get showLemmasWithoutTopic;
  Set<String>
      get selectedLearningStatus; // Values: "new", "due", "practiced", "graduated"
  Set<String> get selectedCardKinds; // Values: "words", "sentences"
  Set<String> get selectedWordTypes; // POS values: "noun", "verb", …
}

/// Callback interface for applying filter changes
typedef FilterUpdateCallback = void Function({
  Set<int>? topicIds,
  bool? showLemmasWithoutTopic,
  Set<String>? learningStatus,
  Set<String>? cardKinds,
  Set<String>? wordTypes,
});
