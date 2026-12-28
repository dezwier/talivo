import 'package:flutter/foundation.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/domain/base_filter_state.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Filter state for a concept list (Learn, Cards): the shared filter values,
/// the learning-script selection and the "no topic" count, kept per user.
abstract class ConceptFilterController extends ChangeNotifier
    with BaseFilterStateMixin, FilterValuesMixin
    implements FilterState {
  ConceptFilterController(this.authProvider, {required this.fixedCardKind}) {
    authProvider.addListener(_onAuthChanged);
    updateUserDependentState();
  }

  @protected
  final AuthProvider authProvider;

  /// The only kind this filter lists: its screen is one of Words or of Phrases.
  final CardKind fixedCardKind;

  /// Default max bins for filter UI when no distribution data (Fibonacci has no cap).
  static const int defaultMaxBinsForFilter = 20;

  Set<String> _selectedLearningScriptCodes = {}; // Empty = all scripts
  int? _totalConceptsWithoutTopic; // For filter sheet "No topic" row

  Set<String> get selectedLearningScriptCodes => _selectedLearningScriptCodes;
  int? get totalConceptsWithoutTopic => _totalConceptsWithoutTopic;

  /// Topic ids selected by [resetFiltersToDefault].
  @protected
  Set<int> get defaultTopicIds;

  /// Called after a filter that changes which concepts are listed changed.
  @protected
  void didChangeFilters() {}

  void _onAuthChanged() {
    updateUserDependentState();
    notifyListeners();
  }

  /// Signed in: all bins selected when none are.
  @protected
  @mustCallSuper
  void updateUserDependentState() {
    if (authProvider.currentUser != null) {
      initializeBinsIfEmpty(defaultMaxBinsForFilter);
    }
  }

  @override
  void dispose() {
    authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }

  bool _apply(bool changed) {
    if (changed) {
      notifyListeners();
      didChangeFilters();
    }
    return changed;
  }

  void setTopicFilter(Set<int> topicIds) =>
      _apply(applyFilterValues(topicIds: topicIds));

  void setShowLemmasWithoutTopic(bool show) =>
      _apply(applyFilterValues(showLemmasWithoutTopic: show));

  void setHasImages(bool has) => _apply(applyFilterValues(hasImages: has));

  void setHasNoImages(bool has) => _apply(applyFilterValues(hasNoImages: has));

  void setHasAudio(bool has) => _apply(applyFilterValues(hasAudio: has));

  void setHasNoAudio(bool has) => _apply(applyFilterValues(hasNoAudio: has));

  void setIsComplete(bool isComplete) =>
      _apply(applyFilterValues(isComplete: isComplete));

  void setIsIncomplete(bool isIncomplete) =>
      _apply(applyFilterValues(isIncomplete: isIncomplete));

  void setTotalConceptsWithoutTopic(int? count) {
    if (_totalConceptsWithoutTopic != count) {
      _totalConceptsWithoutTopic = count;
      notifyListeners();
    }
  }

  void batchUpdateFilters({
    Set<int>? topicIds,
    bool? showLemmasWithoutTopic,
    bool? hasImages,
    bool? hasNoImages,
    bool? hasAudio,
    bool? hasNoAudio,
    bool? isComplete,
    bool? isIncomplete,
    Set<int>? leitnerBins,
    Set<String>? wordTypes,
    Set<String>? learningScriptCodes,
  }) {
    final changed = applyFilterValues(
      topicIds: topicIds,
      showLemmasWithoutTopic: showLemmasWithoutTopic,
      hasImages: hasImages,
      hasNoImages: hasNoImages,
      hasAudio: hasAudio,
      hasNoAudio: hasNoAudio,
      isComplete: isComplete,
      isIncomplete: isIncomplete,
      leitnerBins: leitnerBins,
      wordTypes: wordTypes,
    );
    var scriptChanged = false;
    if (learningScriptCodes != null &&
        !sameStringSet(_selectedLearningScriptCodes, learningScriptCodes)) {
      _selectedLearningScriptCodes = Set<String>.from(learningScriptCodes);
      scriptChanged = true;
    }
    if (scriptChanged && !changed) {
      // Script selection only affects lemma display/export, not the concept list.
      notifyListeners();
    } else {
      _apply(changed);
    }
  }

  void resetFiltersToDefault() {
    resetFilterValues(
      topicIds: defaultTopicIds,
      maxBins:
          authProvider.currentUser != null ? defaultMaxBinsForFilter : null,
    );
    _selectedLearningScriptCodes = {};
    notifyListeners();
    didChangeFilters();
  }

  /// Selected topic ids for the API. Empty = no topic decks selected (the API
  /// then uses `include_without_topic` alone).
  List<int> getEffectiveTopicIds() => selectedTopicIds.toList();

  /// The card_kinds filter for the API: exactly [fixedCardKind].
  String getEffectiveCardKinds() => fixedCardKind.apiValue;

  /// POS filter; omitted for sentences.
  String? getEffectiveWordTypes() => effectiveWordTypesParam(
        selectedWordTypes: selectedWordTypes,
        kind: fixedCardKind,
      );

  String? getEffectiveLeitnerBinsForUser() =>
      getEffectiveLeitnerBins(defaultMaxBinsForFilter);

  /// Non-null non-empty list restricts which script lines show for the learning language.
  List<String>? getEffectiveLearningScriptCodes() {
    if (_selectedLearningScriptCodes.isEmpty) return null;
    return _selectedLearningScriptCodes.toList()..sort();
  }
}
