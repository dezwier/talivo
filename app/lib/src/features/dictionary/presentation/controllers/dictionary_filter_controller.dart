import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/domain/base_filter_state.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Controller for managing dictionary filter state and logic.
class DictionaryFilterController extends ChangeNotifier
    with BaseFilterStateMixin
    implements FilterState {
  final AuthProvider _authProvider;

  // Language filter state - used only for limiting search (does not filter which concepts are shown)
  List<String> _languageCodes =
      []; // Languages to limit search to (does not filter which concepts are shown)
  List<String> _visibleLanguageCodes = []; // Visible languages

  // Own lemmas filter state
  final bool _ownLemmasFilter = false; // Filter for own user id cards

  // Include with filter state
  bool _hasImages =
      true; // Show concepts with images (default: true, means exclude missing images)
  bool _hasNoImages = true; // Show concepts without images
  bool _hasAudio =
      true; // Show concepts with audio (default: true, means exclude missing audio)
  bool _hasNoAudio = true; // Show concepts without audio
  bool _isComplete =
      true; // Show complete concepts (default: true, means exclude incomplete)
  bool _isIncomplete = true; // Show incomplete concepts

  // Topic filter state
  Set<int> _selectedTopicIds =
      {}; // Selected topic IDs (empty means all topics) - will be set to all topics when loaded
  Set<int>?
      _allAvailableTopicIds; // All available topic IDs (used to determine if all are selected)
  bool _showLemmasWithoutTopic =
      true; // Show concepts without a topic (topic_id is null) - default: true
  Set<int> _selectedLeitnerBins = {}; // Will be populated with available bins
  Set<String> _selectedLearningStatus =
      Set.of(kAllLearningStatuses); // All enabled by default
  Set<String> _selectedCardKinds =
      Set.of(kAllCardKinds); // All enabled by default
  Set<String> _selectedWordTypes = Set.of(kAllConceptWordTypes);
  Set<String> _selectedLearningScriptCodes =
      {}; // Empty = all scripts (display + export only)

  // FilterState interface getters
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
  // Used for API params (getEffective*), not in filter sheet UI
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
  Set<String> get selectedLearningScriptCodes => _selectedLearningScriptCodes;

  // Concept counts - fetched separately and not affected by search
  int?
      _totalConceptCount; // Total count of all concepts (doesn't change during search)
  int?
      _totalConceptsWithoutTopic; // Count of concepts that have no topic (for filter sheet chip)

  // Callback for when filters change (to trigger reload)
  VoidCallback? onFiltersChanged;

  /// When true, filter changes do not trigger a reload (used during initial setup).
  bool _isInitializing = false;

  DictionaryFilterController(this._authProvider) {
    _authProvider.addListener(_onAuthChanged);
    _updateUserDependentState();
  }

  void _onAuthChanged() {
    _updateUserDependentState();
    notifyListeners();
  }

  static const int _defaultMaxBinsForFilter = 20;

  void _updateUserDependentState() {
    final user = _authProvider.currentUser;
    if (user != null) {
      if (_selectedLeitnerBins.isEmpty) {
        _selectedLeitnerBins = Set<int>.from(
            List.generate(_defaultMaxBinsForFilter, (index) => index + 1));
      }
    }
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }

  // Getters
  List<String> get languageCodes => _languageCodes;
  List<String> get visibleLanguageCodes => _visibleLanguageCodes;
  int? get totalConceptCount => _totalConceptCount;
  int? get totalConceptsWithoutTopic => _totalConceptsWithoutTopic;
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

  void setTopicFilter(Set<int> topicIds) {
    if (_selectedTopicIds != topicIds) {
      _selectedTopicIds = topicIds;
      notifyListeners();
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
    if (previouslyAvailable.any((id) => !_selectedTopicIds.contains(id))) {
      return false;
    }
    final validSelected = _selectedTopicIds.intersection(allTopicIds);
    final next = validSelected.union(newIds);
    if (next.length == _selectedTopicIds.length &&
        next.containsAll(_selectedTopicIds)) {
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

    if (hasNoTopic && !_showLemmasWithoutTopic) {
      nextIncludeNoTopic = true;
    }

    if (topicIds.isNotEmpty) {
      final missing = topicIds.difference(_selectedTopicIds);
      if (missing.isNotEmpty) {
        nextTopicIds = _selectedTopicIds.union(topicIds);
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

  void setShowLemmasWithoutTopic(bool show) {
    if (_showLemmasWithoutTopic != show) {
      _showLemmasWithoutTopic = show;
      notifyListeners();
      _triggerReload();
    }
  }

  void setHasImages(bool has) {
    if (_hasImages != has) {
      _hasImages = has;
      notifyListeners();
      _triggerReload();
    }
  }

  void setHasNoImages(bool has) {
    if (_hasNoImages != has) {
      _hasNoImages = has;
      notifyListeners();
      _triggerReload();
    }
  }

  void setHasAudio(bool has) {
    if (_hasAudio != has) {
      _hasAudio = has;
      notifyListeners();
      _triggerReload();
    }
  }

  void setHasNoAudio(bool has) {
    if (_hasNoAudio != has) {
      _hasNoAudio = has;
      notifyListeners();
      _triggerReload();
    }
  }

  void setIsComplete(bool isComplete) {
    if (_isComplete != isComplete) {
      _isComplete = isComplete;
      notifyListeners();
      _triggerReload();
    }
  }

  void setIsIncomplete(bool isIncomplete) {
    if (_isIncomplete != isIncomplete) {
      _isIncomplete = isIncomplete;
      notifyListeners();
      _triggerReload();
    }
  }

  void setTotalConceptCount(int? count) {
    if (_totalConceptCount != count) {
      _totalConceptCount = count;
      notifyListeners();
    }
  }

  void setTotalConceptsWithoutTopic(int? count) {
    if (_totalConceptsWithoutTopic != count) {
      _totalConceptsWithoutTopic = count;
      notifyListeners();
    }
  }

  void setAllAvailableTopicIds(Set<int> topicIds) {
    _allAvailableTopicIds = topicIds;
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
    Set<String>? learningStatus,
    Set<String>? cardKinds,
    Set<String>? wordTypes,
    Set<String>? learningScriptCodes,
  }) {
    bool hasChanges = false;
    bool anyNonScriptChange = false;

    if (topicIds != null && _selectedTopicIds != topicIds) {
      _selectedTopicIds = topicIds;
      hasChanges = true;
      anyNonScriptChange = true;
    }
    if (showLemmasWithoutTopic != null &&
        _showLemmasWithoutTopic != showLemmasWithoutTopic) {
      _showLemmasWithoutTopic = showLemmasWithoutTopic;
      hasChanges = true;
      anyNonScriptChange = true;
    }
    if (hasImages != null && _hasImages != hasImages) {
      _hasImages = hasImages;
      hasChanges = true;
      anyNonScriptChange = true;
    }
    if (hasNoImages != null && _hasNoImages != hasNoImages) {
      _hasNoImages = hasNoImages;
      hasChanges = true;
      anyNonScriptChange = true;
    }
    if (hasAudio != null && _hasAudio != hasAudio) {
      _hasAudio = hasAudio;
      hasChanges = true;
      anyNonScriptChange = true;
    }
    if (hasNoAudio != null && _hasNoAudio != hasNoAudio) {
      _hasNoAudio = hasNoAudio;
      hasChanges = true;
      anyNonScriptChange = true;
    }
    if (isComplete != null && _isComplete != isComplete) {
      _isComplete = isComplete;
      hasChanges = true;
      anyNonScriptChange = true;
    }
    if (isIncomplete != null && _isIncomplete != isIncomplete) {
      _isIncomplete = isIncomplete;
      hasChanges = true;
      anyNonScriptChange = true;
    }
    if (leitnerBins != null && _selectedLeitnerBins != leitnerBins) {
      _selectedLeitnerBins = leitnerBins;
      hasChanges = true;
      anyNonScriptChange = true;
    }
    if (learningStatus != null) {
      bool setsAreDifferent =
          _selectedLearningStatus.length != learningStatus.length;
      if (!setsAreDifferent) {
        setsAreDifferent =
            !_selectedLearningStatus.containsAll(learningStatus) ||
                !learningStatus.containsAll(_selectedLearningStatus);
      }
      if (setsAreDifferent) {
        _selectedLearningStatus = Set<String>.from(learningStatus);
        hasChanges = true;
        anyNonScriptChange = true;
      }
    }
    if (cardKinds != null) {
      bool setsAreDifferent = _selectedCardKinds.length != cardKinds.length;
      if (!setsAreDifferent) {
        setsAreDifferent = !_selectedCardKinds.containsAll(cardKinds) ||
            !cardKinds.containsAll(_selectedCardKinds);
      }
      if (setsAreDifferent) {
        _selectedCardKinds = Set<String>.from(cardKinds);
        hasChanges = true;
        anyNonScriptChange = true;
      }
    }
    if (wordTypes != null) {
      bool setsAreDifferent = _selectedWordTypes.length != wordTypes.length;
      if (!setsAreDifferent) {
        setsAreDifferent = !_selectedWordTypes.containsAll(wordTypes) ||
            !wordTypes.containsAll(_selectedWordTypes);
      }
      if (setsAreDifferent) {
        _selectedWordTypes = Set<String>.from(wordTypes);
        hasChanges = true;
        anyNonScriptChange = true;
      }
    }

    bool scriptChange = false;
    if (learningScriptCodes != null) {
      bool setsAreDifferent =
          _selectedLearningScriptCodes.length != learningScriptCodes.length;
      if (!setsAreDifferent) {
        setsAreDifferent =
            !_selectedLearningScriptCodes.containsAll(learningScriptCodes) ||
                !learningScriptCodes.containsAll(_selectedLearningScriptCodes);
      }
      if (setsAreDifferent) {
        _selectedLearningScriptCodes = Set<String>.from(learningScriptCodes);
        hasChanges = true;
        scriptChange = true;
      }
    }

    if (hasChanges) {
      notifyListeners();
      // Script selection only affects lemma display/export, not concept list.
      if (anyNonScriptChange || !scriptChange) {
        _triggerReload();
      }
    }
  }

  void resetFiltersToDefault() {
    // Reset include with filters: all on
    _hasImages = true;
    _hasNoImages = true;
    _hasAudio = true;
    _hasNoAudio = true;
    _isComplete = true;
    _isIncomplete = true;

    // Reset topic filter: all topics selected + include no-topic
    _selectedTopicIds = _allAvailableTopicIds != null
        ? Set<int>.from(_allAvailableTopicIds!)
        : <int>{};
    _showLemmasWithoutTopic = true;

    final user = _authProvider.currentUser;
    if (user != null) {
      _selectedLeitnerBins = Set<int>.from(
          List.generate(_defaultMaxBinsForFilter, (index) => index + 1));
    }

    // Reset learning status: all statuses
    _selectedLearningStatus = Set.of(kAllLearningStatuses);
    _selectedCardKinds = Set.of(kAllCardKinds);
    _selectedWordTypes = Set.of(kAllConceptWordTypes);
    _selectedLearningScriptCodes = {};

    notifyListeners();
    _triggerReload();
  }

  /// Selected topic IDs for the API. Empty = no topics selected (backend returns only no-topic or only with-topic per include_without_topic).
  List<int> getEffectiveTopicIds() => _selectedTopicIds.toList();

  /// Topic ids for dictionary API calls. See [ConceptFilterSheetPrefs.topicIdsForApi].
  List<int>? topicIdsForApi() {
    final all = _allAvailableTopicIds;
    if (all == null) return _selectedTopicIds.toList();
    return ConceptFilterSheetPrefs.topicIdsForApi(
      selectedTopicIds: _selectedTopicIds,
      allAvailableTopicIds: all,
      includeWithoutTopic: _showLemmasWithoutTopic,
    );
  }

  List<int>? availableTopicIdsForApi() {
    final all = _allAvailableTopicIds;
    if (all == null) return null;
    return ConceptFilterSheetPrefs.availableTopicIdsForApi(
      selectedTopicIds: _selectedTopicIds,
      allAvailableTopicIds: all,
    );
  }

  String? getEffectiveLeitnerBinsForUser() {
    return getEffectiveLeitnerBins(_defaultMaxBinsForFilter);
  }

  /// Non-null non-empty list restricts which script lines show for the learning language.
  List<String>? getEffectiveLearningScriptCodes() {
    if (_selectedLearningScriptCodes.isEmpty) return null;
    final out = _selectedLearningScriptCodes.toList()..sort();
    return out;
  }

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
