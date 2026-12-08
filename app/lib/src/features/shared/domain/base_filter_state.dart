import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';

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

  @override
  Set<String> get selectedCardKinds;

  @override
  Set<String> get selectedWordTypes;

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
    if (selectedLeitnerBins.isEmpty) {
      return null; // All bins selected (empty set means all)
    }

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
  String? getEffectiveLearningStatus() =>
      learningStatusParam(selectedLearningStatus);

  /// Get effective card_kinds filter (comma-separated string, or null if all kinds selected)
  String? getEffectiveCardKinds() => cardKindsParam(selectedCardKinds);

  /// POS filter; omitted unless Words is selected in the type facet.
  String? getEffectiveWordTypes() => effectiveWordTypesParam(
        selectedWordTypes: selectedWordTypes,
        selectedCardKinds: selectedCardKinds,
      );
}

/// Stored filter values shared by every concept filter (Learn, Cards, Profile).
///
/// Starts with everything included: all media/completeness options on, no
/// topic decks, concepts without a topic shown, every status, kind and word type.
mixin FilterValuesMixin on BaseFilterStateMixin {
  bool _hasImages = true;
  bool _hasNoImages = true;
  bool _hasAudio = true;
  bool _hasNoAudio = true;
  bool _isComplete = true;
  bool _isIncomplete = true;
  Set<int> _selectedTopicIds = {};
  bool _showLemmasWithoutTopic = true;
  Set<int> _selectedLeitnerBins = {};
  Set<String> _selectedLearningStatus = Set.of(kAllLearningStatuses);
  Set<String> _selectedCardKinds = Set.of(kAllCardKinds);
  Set<String> _selectedWordTypes = Set.of(kAllConceptWordTypes);

  @override
  Set<int> get selectedTopicIds => _selectedTopicIds;
  @override
  bool get showLemmasWithoutTopic => _showLemmasWithoutTopic;
  @override
  Set<String> get selectedLearningStatus => _selectedLearningStatus;
  @override
  Set<String> get selectedCardKinds => _selectedCardKinds;
  @override
  Set<String> get selectedWordTypes => _selectedWordTypes;
  @override
  bool get hasImages => _hasImages;
  @override
  bool get hasNoImages => _hasNoImages;
  @override
  bool get hasAudio => _hasAudio;
  @override
  bool get hasNoAudio => _hasNoAudio;
  @override
  bool get isComplete => _isComplete;
  @override
  bool get isIncomplete => _isIncomplete;
  @override
  Set<int> get selectedLeitnerBins => _selectedLeitnerBins;

  /// Applies every non-null value; returns whether anything changed.
  /// Topic ids and bins compare by identity, string sets by contents (and are copied).
  bool applyFilterValues({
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
    var changed = false;
    if (topicIds != null && _selectedTopicIds != topicIds) {
      _selectedTopicIds = topicIds;
      changed = true;
    }
    if (showLemmasWithoutTopic != null &&
        _showLemmasWithoutTopic != showLemmasWithoutTopic) {
      _showLemmasWithoutTopic = showLemmasWithoutTopic;
      changed = true;
    }
    if (hasImages != null && _hasImages != hasImages) {
      _hasImages = hasImages;
      changed = true;
    }
    if (hasNoImages != null && _hasNoImages != hasNoImages) {
      _hasNoImages = hasNoImages;
      changed = true;
    }
    if (hasAudio != null && _hasAudio != hasAudio) {
      _hasAudio = hasAudio;
      changed = true;
    }
    if (hasNoAudio != null && _hasNoAudio != hasNoAudio) {
      _hasNoAudio = hasNoAudio;
      changed = true;
    }
    if (isComplete != null && _isComplete != isComplete) {
      _isComplete = isComplete;
      changed = true;
    }
    if (isIncomplete != null && _isIncomplete != isIncomplete) {
      _isIncomplete = isIncomplete;
      changed = true;
    }
    if (leitnerBins != null && _selectedLeitnerBins != leitnerBins) {
      _selectedLeitnerBins = leitnerBins;
      changed = true;
    }
    if (learningStatus != null &&
        !sameStringSet(_selectedLearningStatus, learningStatus)) {
      _selectedLearningStatus = Set<String>.from(learningStatus);
      changed = true;
    }
    if (cardKinds != null && !sameStringSet(_selectedCardKinds, cardKinds)) {
      _selectedCardKinds = Set<String>.from(cardKinds);
      changed = true;
    }
    if (wordTypes != null && !sameStringSet(_selectedWordTypes, wordTypes)) {
      _selectedWordTypes = Set<String>.from(wordTypes);
      changed = true;
    }
    return changed;
  }

  /// Back to everything included, with [topicIds] selected; bins become
  /// 1..[maxBins] when given and stay as they are otherwise.
  void resetFilterValues({required Set<int> topicIds, int? maxBins}) {
    _hasImages = true;
    _hasNoImages = true;
    _hasAudio = true;
    _hasNoAudio = true;
    _isComplete = true;
    _isIncomplete = true;
    _selectedTopicIds = topicIds;
    _showLemmasWithoutTopic = true;
    if (maxBins != null) _selectedLeitnerBins = allLeitnerBins(maxBins);
    _selectedLearningStatus = Set.of(kAllLearningStatuses);
    _selectedCardKinds = Set.of(kAllCardKinds);
    _selectedWordTypes = Set.of(kAllConceptWordTypes);
  }

  /// Selects bins 1..[maxBins] when none are selected yet.
  void initializeBinsIfEmpty(int maxBins) {
    if (_selectedLeitnerBins.isEmpty) {
      _selectedLeitnerBins = allLeitnerBins(maxBins);
    }
  }
}

/// Bins 1..[maxBins].
Set<int> allLeitnerBins(int maxBins) =>
    Set<int>.from(List.generate(maxBins, (index) => index + 1));

/// Whether [a] and [b] hold the same strings.
bool sameStringSet(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b) && b.containsAll(a);
