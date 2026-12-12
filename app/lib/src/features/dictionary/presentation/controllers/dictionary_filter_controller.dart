import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/providers/concept_filter_controller.dart';
import 'package:flutter/foundation.dart';

/// Controller for managing dictionary filter state and logic.
class DictionaryFilterController extends ConceptFilterController {
  DictionaryFilterController(super.authProvider);

  // Language filter state - used only for limiting search (does not filter which concepts are shown)
  List<String> _languageCodes =
      []; // Languages to limit search to (does not filter which concepts are shown)
  List<String> _visibleLanguageCodes = []; // Visible languages

  // Own lemmas filter state
  final bool _ownLemmasFilter = false; // Filter for own user id cards

  Set<int>?
      _allAvailableTopicIds; // All available topic IDs (used to determine if all are selected)

  // Concept counts - fetched separately and not affected by search
  int?
      _totalConceptCount; // Total count of all concepts (doesn't change during search)

  // Callback for when filters change (to trigger reload)
  VoidCallback? onFiltersChanged;

  /// When true, filter changes do not trigger a reload (used during initial setup).
  bool _isInitializing = false;
  bool get isInitializing => _isInitializing;

  @override
  Set<int> get defaultTopicIds => _allAvailableTopicIds != null
      ? Set<int>.from(_allAvailableTopicIds!)
      : <int>{};

  // Getters
  List<String> get languageCodes => _languageCodes;
  List<String> get visibleLanguageCodes => _visibleLanguageCodes;
  int? get totalConceptCount => _totalConceptCount;
  bool get ownLemmasFilter => _ownLemmasFilter;
  Set<int>? get allAvailableTopicIds => _allAvailableTopicIds;

  // Setters
  void setLanguageCodes(List<String> languageCodes) {
    final currentSet = _languageCodes.toSet();
    final newSet = languageCodes.toSet();
    if (currentSet != newSet) {
      _languageCodes = languageCodes;
      notifyListeners();
    }
  }

  void setVisibleLanguageCodes(List<String> visibleLanguageCodes) {
    final currentSet = _visibleLanguageCodes.toSet();
    final newSet = visibleLanguageCodes.toSet();
    if (currentSet != newSet) {
      _visibleLanguageCodes = visibleLanguageCodes;
      _triggerReload();
    }
  }

  /// Adds newly available topic deck ids to the active selection (e.g. new deck).
  /// Returns true when selection changed (triggers a dictionary reload).
  bool absorbNewlyIntroducedTopicIds(
    Set<int> allTopicIds, {
    Set<int>? previouslyAvailable,
  }) {
    if (previouslyAvailable == null || previouslyAvailable.isEmpty) {
      return false;
    }
    final newIds = allTopicIds.difference(previouslyAvailable);
    if (newIds.isEmpty) return false;
    // Only expand when every previously known deck is already selected (All).
    // A subset (including a single hub deck) must not grow into a multi-select.
    if (previouslyAvailable.any((id) => !selectedTopicIds.contains(id))) {
      return false;
    }
    final validSelected = selectedTopicIds.intersection(allTopicIds);
    final next = validSelected.union(newIds);
    if (next.length == selectedTopicIds.length &&
        next.containsAll(selectedTopicIds)) {
      return false;
    }
    setTopicFilter(next);
    return true;
  }

  /// Turns on filter chips for a newly created/edited concept so it stays visible.
  ///
  /// [topicIds] — deck ids on the concept; empty means no-topic-only.
  /// Returns true when filters changed (triggers a dictionary reload).
  bool enableFiltersForConceptTopics({
    required Set<int> topicIds,
    required bool hasNoTopic,
  }) {
    Set<int>? nextTopicIds;
    bool? nextIncludeNoTopic;

    if (hasNoTopic && !showLemmasWithoutTopic) {
      nextIncludeNoTopic = true;
    }

    if (topicIds.isNotEmpty) {
      final missing = topicIds.difference(selectedTopicIds);
      if (missing.isNotEmpty) {
        nextTopicIds = selectedTopicIds.union(topicIds);
      }
    }

    if (nextTopicIds == null && nextIncludeNoTopic == null) {
      return false;
    }

    batchUpdateFilters(
      topicIds: nextTopicIds,
      showLemmasWithoutTopic: nextIncludeNoTopic,
    );
    return true;
  }

  void setTotalConceptCount(int? count) {
    if (_totalConceptCount != count) {
      _totalConceptCount = count;
      notifyListeners();
    }
  }

  void setAllAvailableTopicIds(Set<int> topicIds) {
    _allAvailableTopicIds = topicIds;
  }

  /// Topic ids for dictionary API calls. See [ConceptFilterSheetPrefs.topicIdsForApi].
  List<int>? topicIdsForApi() {
    final all = _allAvailableTopicIds;
    if (all == null) return selectedTopicIds.toList();
    return ConceptFilterSheetPrefs.topicIdsForApi(
      selectedTopicIds: selectedTopicIds,
      allAvailableTopicIds: all,
      includeWithoutTopic: showLemmasWithoutTopic,
    );
  }

  List<int>? availableTopicIdsForApi() {
    final all = _allAvailableTopicIds;
    if (all == null) return null;
    return ConceptFilterSheetPrefs.availableTopicIdsForApi(
      selectedTopicIds: selectedTopicIds,
      allAvailableTopicIds: all,
    );
  }

  @override
  void didChangeFilters() => _triggerReload();

  void _triggerReload() {
    if (_isInitializing) return;
    onFiltersChanged?.call();
  }

  void beginInitialization() {
    _isInitializing = true;
  }

  void endInitialization() {
    _isInitializing = false;
  }
}
