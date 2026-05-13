import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/domain/base_filter_state.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';

/// Filter state for profile statistics.
class ProfileFilterState with BaseFilterStateMixin implements FilterState {
  Set<int> _selectedTopicIds = {};
  bool _showLemmasWithoutTopic = true;
  bool _hasImages = true;
  bool _hasNoImages = true;
  bool _hasAudio = true;
  bool _hasNoAudio = true;
  bool _isComplete = true;
  bool _isIncomplete = true;
  Set<int> _selectedLeitnerBins = {}; // Will be initialized with all bins (1 to maxBins)
  Set<String> _selectedLearningStatus = Set.of(kAllLearningStatuses); // All enabled by default

  // FilterState interface getters
  @override
  Set<int> get selectedTopicIds => _selectedTopicIds;

  @override
  bool get showLemmasWithoutTopic => _showLemmasWithoutTopic;

  @override
  Set<String> get selectedLearningStatus => _selectedLearningStatus;

  // Used for API params (getEffective*), not in filter sheet UI
  bool get hasImages => _hasImages;
  bool get hasNoImages => _hasNoImages;
  bool get hasAudio => _hasAudio;
  bool get hasNoAudio => _hasNoAudio;
  bool get isComplete => _isComplete;
  bool get isIncomplete => _isIncomplete;
  Set<int> get selectedLeitnerBins => _selectedLeitnerBins;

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
  }) {
    if (topicIds != null) _selectedTopicIds = topicIds;
    if (showLemmasWithoutTopic != null) _showLemmasWithoutTopic = showLemmasWithoutTopic;
    if (hasImages != null) _hasImages = hasImages;
    if (hasNoImages != null) _hasNoImages = hasNoImages;
    if (hasAudio != null) _hasAudio = hasAudio;
    if (hasNoAudio != null) _hasNoAudio = hasNoAudio;
    if (isComplete != null) _isComplete = isComplete;
    if (isIncomplete != null) _isIncomplete = isIncomplete;
    if (leitnerBins != null) _selectedLeitnerBins = leitnerBins;
    if (learningStatus != null) _selectedLearningStatus = learningStatus;
  }

  // Convert to API parameters (using mixin methods)
  int? get hasImagesParam => getEffectiveHasImages();
  int? get hasAudioParam => getEffectiveHasAudio();
  int? get isCompleteParam => getEffectiveIsComplete();
  List<int>? get topicIdsParam => _selectedTopicIds.isEmpty ? null : _selectedTopicIds.toList();

  /// Get effective leitner_bins filter (comma-separated string, or null if all bins selected)
  /// Uses the mixin method
  String? getLeitnerBinsParam(int maxBins) {
    return getEffectiveLeitnerBins(maxBins);
  }
  
  /// Initialize all bins (1 to maxBins) if empty
  void initializeBinsIfEmpty(int maxBins) {
    if (_selectedLeitnerBins.isEmpty) {
      _selectedLeitnerBins = Set<int>.from(List.generate(maxBins, (index) => index + 1));
    }
  }

  /// Get effective learning_status filter (comma-separated string, or null if all statuses selected)
  /// Uses the mixin method
  String? getLearningStatusParam() {
    return getEffectiveLearningStatus();
  }

  /// Reset all filters to default values
  void resetFiltersToDefault(int maxBins) {
    // Reset include with filters: all on
    _hasImages = true;
    _hasNoImages = true;
    _hasAudio = true;
    _hasNoAudio = true;
    _isComplete = true;
    _isIncomplete = true;

    // Reset topic filter: all topics (empty set means all)
    _selectedTopicIds = {};
    _showLemmasWithoutTopic = true;

    // Reset leitner bins: all bins (will be set based on user's maxBins)
    _selectedLeitnerBins = Set<int>.from(List.generate(maxBins, (index) => index + 1));

    // Reset learning status: all statuses
    _selectedLearningStatus = Set.of(kAllLearningStatuses);
  }
}

