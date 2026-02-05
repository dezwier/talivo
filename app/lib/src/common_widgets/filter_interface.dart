/// Interface for filter state that can be used with the generic filter sheet
abstract class FilterState {
  Set<int> get selectedTopicIds;
  bool get showLemmasWithoutTopic;
  bool get hasImages;
  bool get hasNoImages;
  bool get hasAudio;
  bool get hasNoAudio;
  bool get isComplete;
  bool get isIncomplete;
  Set<int> get selectedLeitnerBins;
  Set<String> get selectedLearningStatus; // Values: "new", "due", "practiced", "graduated"
}

/// Callback interface for applying filter changes
typedef FilterUpdateCallback = void Function({
  Set<int>? topicIds,
  bool? showLemmasWithoutTopic,
  bool? hasImages,
  bool? hasNoImages,
  bool? hasAudio,
  bool? hasNoAudio,
  bool? isComplete,
  bool? isIncomplete,
  Set<int>? leitnerBins,
  Set<String>? learningStatus,
});

