import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/domain/base_filter_state.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart' show DictionaryStateController, SortOption;

/// Controller for managing dictionary filter state and logic.
class DictionaryFilterController extends ChangeNotifier with BaseFilterStateMixin implements FilterState {
  final AuthProvider _authProvider;
  final DictionaryStateController _stateController;
  
  // Language filter state - used only for limiting search (does not filter which concepts are shown)
  List<String> _languageCodes = []; // Languages to limit search to (does not filter which concepts are shown)
  List<String> _visibleLanguageCodes = []; // Visible languages
  
  // Own lemmas filter state
  bool _ownLemmasFilter = false; // Filter for own user id cards

  // Include with filter state
  bool _hasImages = true; // Show concepts with images (default: true, means exclude missing images)
  bool _hasNoImages = true; // Show concepts without images
  bool _hasAudio = true; // Show concepts with audio (default: true, means exclude missing audio)
  bool _hasNoAudio = true; // Show concepts without audio
  bool _isComplete = true; // Show complete concepts (default: true, means exclude incomplete)
  bool _isIncomplete = true; // Show incomplete concepts

  // Topic filter state
  Set<int> _selectedTopicIds = {}; // Selected topic IDs (empty means all topics) - will be set to all topics when loaded
  Set<int>? _allAvailableTopicIds; // All available topic IDs (used to determine if all are selected)
  bool _showLemmasWithoutTopic = true; // Show concepts without a topic (topic_id is null) - default: true
  Set<int> _selectedLeitnerBins = {}; // Will be populated with available bins
  Set<String> _selectedLearningStatus = {'new', 'due', 'practiced', 'graduated'}; // All enabled by default
  Set<String> _selectedLearningScriptCodes = {}; // Empty = all scripts (display + export only)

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
  Set<String> get selectedLearningScriptCodes => _selectedLearningScriptCodes;

  // Concept counts - fetched separately and not affected by search
  int? _totalConceptCount; // Total count of all concepts (doesn't change during search)
  int? _totalConceptsWithoutTopic; // Count of concepts that have no topic (for filter sheet chip)
  
  // Callback for when filters change (to trigger reload)
  VoidCallback? onFiltersChanged;

  /// When true, filter changes do not trigger a reload (used during initial setup).
  bool _isInitializing = false;

  DictionaryFilterController(this._authProvider, this._stateController) {
    _authProvider.addListener(_onAuthChanged);
    _updateUserDependentState();
  }
  
  // Factory constructor for when state controller is not yet available
  factory DictionaryFilterController.create(AuthProvider authProvider) {
    final stateController = DictionaryStateController();
    return DictionaryFilterController(authProvider, stateController);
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
        _selectedLeitnerBins = Set<int>.from(List.generate(_defaultMaxBinsForFilter, (index) => index + 1));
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
    Set<String>? learningScriptCodes,
  }) {
    bool hasChanges = false;
    bool anyNonScriptChange = false;

    if (topicIds != null && _selectedTopicIds != topicIds) {
      _selectedTopicIds = topicIds;
      hasChanges = true;
      anyNonScriptChange = true;
    }
    if (showLemmasWithoutTopic != null && _showLemmasWithoutTopic != showLemmasWithoutTopic) {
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
      bool setsAreDifferent = _selectedLearningStatus.length != learningStatus.length;
      if (!setsAreDifferent) {
        setsAreDifferent = !_selectedLearningStatus.containsAll(learningStatus) || 
                          !learningStatus.containsAll(_selectedLearningStatus);
      }
      if (setsAreDifferent) {
        _selectedLearningStatus = Set<String>.from(learningStatus);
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
      _selectedLeitnerBins = Set<int>.from(List.generate(_defaultMaxBinsForFilter, (index) => index + 1));
    }

    // Reset learning status: all statuses
    _selectedLearningStatus = {'new', 'due', 'practiced', 'graduated'};
    _selectedLearningScriptCodes = {};

    notifyListeners();
    _triggerReload();
  }
  
  /// Selected topic IDs for the API. Empty = no topics selected (backend returns only no-topic or only with-topic per include_without_topic).
  List<int> getEffectiveTopicIds() => _selectedTopicIds.toList();
  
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
