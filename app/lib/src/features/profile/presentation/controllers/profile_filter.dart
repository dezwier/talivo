import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/domain/base_filter_state.dart';

/// Filter state for profile statistics.
class ProfileFilter
    with BaseFilterStateMixin, FilterValuesMixin
    implements FilterState {
  // Setters
  void updateFilters({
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
    Set<String>? cardKinds,
    Set<String>? wordTypes,
  }) {
    applyFilterValues(
      topicIds: topicIds,
      showLemmasWithoutTopic: showLemmasWithoutTopic,
      hasImages: hasImages,
      hasNoImages: hasNoImages,
      hasAudio: hasAudio,
      hasNoAudio: hasNoAudio,
      isComplete: isComplete,
      isIncomplete: isIncomplete,
      leitnerBins: leitnerBins,
      learningStatus: learningStatus,
      cardKinds: cardKinds,
      wordTypes: wordTypes,
    );
  }

  // Convert to API parameters (using mixin methods)
  int? get hasImagesParam => getEffectiveHasImages();
  int? get hasAudioParam => getEffectiveHasAudio();
  int? get isCompleteParam => getEffectiveIsComplete();
  List<int>? get topicIdsParam =>
      selectedTopicIds.isEmpty ? null : selectedTopicIds.toList();

  /// Get effective leitner_bins filter (comma-separated string, or null if all bins selected)
  String? getLeitnerBinsParam(int maxBins) => getEffectiveLeitnerBins(maxBins);

  /// Get effective learning_status filter (comma-separated string, or null if all statuses selected)
  String? getLearningStatusParam() => getEffectiveLearningStatus();

  /// Reset all filters to default values: all topics (empty set means all), bins 1..[maxBins].
  void resetFiltersToDefault(int maxBins) =>
      resetFilterValues(topicIds: {}, maxBins: maxBins);
}
