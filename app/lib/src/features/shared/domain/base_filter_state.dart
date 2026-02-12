import 'package:archipelago/src/common_widgets/filter_interface.dart';

/// Mixin that provides common filter logic implementations.
/// Controllers and filter state classes can use this mixin for consistent filter behavior.
/// 
/// Classes using this mixin must implement FilterState interface.
mixin BaseFilterStateMixin implements FilterState {
  // These should be implemented by subclasses (FilterState interface)
  @override
  Set<int> get selectedTopicIds;

  @override
  bool get showLemmasWithoutTopic;

  @override
  Set<String> get selectedLearningStatus;

  // Used by getEffective* methods for API params (not exposed in filter sheet)
  bool get hasImages;
  bool get hasNoImages;
  bool get hasAudio;
  bool get hasNoAudio;
  bool get isComplete;
  bool get isIncomplete;
  Set<int> get selectedLeitnerBins;

  /// Get effective has_images filter (1, 0, or null)
  /// Returns: 1 = include only concepts with images, 0 = include only concepts without images, null = include all
  int? getEffectiveHasImages() {
    if (hasImages && !hasNoImages) {
      return 1; // Only "Has Images" selected -> include only concepts with images
    } else if (!hasImages && hasNoImages) {
      return 0; // Only "Has no Images" selected -> include only concepts without images
    }
    // Both selected or neither selected -> include all
    return null;
  }

  /// Get effective has_audio filter (1, 0, or null)
  /// Returns: 1 = include only concepts with audio, 0 = include only concepts without audio, null = include all
  int? getEffectiveHasAudio() {
    if (hasAudio && !hasNoAudio) {
      return 1; // Only "Has Audio" selected -> include only concepts with audio
    } else if (!hasAudio && hasNoAudio) {
      return 0; // Only "Has no Audio" selected -> include only concepts without audio
    }
    // Both selected or neither selected -> include all
    return null;
  }

  /// Get effective is_complete filter (1, 0, or null)
  /// Returns: 1 = include only complete concepts, 0 = include only incomplete concepts, null = include all
  int? getEffectiveIsComplete() {
    if (isComplete && !isIncomplete) {
      return 1; // Only "Is Complete" selected -> include only complete concepts
    } else if (!isComplete && isIncomplete) {
      return 0; // Only "Is Incomplete" selected -> include only incomplete concepts
    }
    // Both selected or neither selected -> include all
    return null;
  }

  /// Get effective leitner_bins filter (comma-separated string, or null if all bins selected)
  /// Optimization: Returns null if all bins (1 to maxBins) are selected to skip backend joins
  /// 
  /// [maxBins] - Maximum number of bins (from user's Leitner config)
  String? getEffectiveLeitnerBins(int maxBins) {
    if (selectedLeitnerBins.isEmpty) return null; // All bins selected (empty set means all)
    
    // Generate all bins from 1 to maxBins
    final allBins = Set<int>.from(List.generate(maxBins, (index) => index + 1));
    
    // If all bins (1 to maxBins) are selected, return null (no filtering)
    if (selectedLeitnerBins.length == allBins.length && 
        selectedLeitnerBins.containsAll(allBins)) {
      return null; // All bins selected
    }
    
    final sortedBins = selectedLeitnerBins.toList()..sort();
    return sortedBins.join(',');
  }

  /// Get effective learning_status filter (comma-separated string, or null if all statuses selected)
  /// Optimization: Returns null if all statuses are selected to skip backend joins
  String? getEffectiveLearningStatus() {
    const allStatuses = {'new', 'due', 'practiced', 'graduated'};
    // Empty set means all statuses selected (no filter)
    if (selectedLearningStatus.isEmpty) return null;
    // If all statuses are selected, return null (no filter needed)
    if (selectedLearningStatus.length == allStatuses.length &&
        selectedLearningStatus.containsAll(allStatuses) &&
        allStatuses.containsAll(selectedLearningStatus)) {
      return null; // All statuses selected
    }
    // Otherwise, return comma-separated list of selected statuses
    final sortedStatuses = selectedLearningStatus.toList()..sort();
    return sortedStatuses.join(',');
  }
}

