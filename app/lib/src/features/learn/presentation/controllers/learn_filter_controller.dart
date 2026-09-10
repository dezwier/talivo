import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/domain/base_filter_state.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Controller for managing learn filter state and logic.
class LearnFilterController extends ChangeNotifier
    with BaseFilterStateMixin
    implements FilterState {
  final AuthProvider _authProvider;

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
      {}; // Selected topic IDs (empty = none; all decks = every id in set)
  bool _showLemmasWithoutTopic =
      true; // Show concepts without a topic (topic_id is null) - default: true
  Set<int> _selectedLeitnerBins = {}; // Used for API (default all bins)
  Set<String> _selectedLearningStatus =
      Set.of(kAllLearningStatuses); // All enabled by default
  Set<String> _selectedCardKinds =
      Set.of(kAllCardKinds); // All enabled by default
  Set<String> _selectedWordTypes = Set.of(kAllConceptWordTypes);
  Set<String> _selectedLearningScriptCodes = {}; // Empty = all scripts
  int? _totalConceptsWithoutTopic; // For filter sheet "No topic" row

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
  int? get totalConceptsWithoutTopic => _totalConceptsWithoutTopic;

  /// Tracks the last user id so we can reset topic selection when user switches.
  int? _previousUserId;

  LearnFilterController(this._authProvider) {
    _authProvider.addListener(_onAuthChanged);
    _updateUserDependentState();
  }

  void _onAuthChanged() {
    _updateUserDependentState();
    notifyListeners();
  }

  /// Default max bins for filter UI when no distribution data (Fibonacci has no cap).
  static const int defaultMaxBinsForFilter = 20;

  void _updateUserDependentState() {
    final user = _authProvider.currentUser;
    final userId = user?.id;

    // On login, logout, or user switch: reset topic selection so the learn screen
    // will set "all topics" for the new user when topics load (all cards + all topic
    // buttons enabled in filter sheet).
    if (userId != _previousUserId) {
      _previousUserId = userId;
      _selectedTopicIds = {};
    }

    if (user != null) {
      if (_selectedLeitnerBins.isEmpty) {
        _selectedLeitnerBins = Set<int>.from(
            List.generate(defaultMaxBinsForFilter, (index) => index + 1));
      }
    }
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }

  // Setters
  void setTopicFilter(Set<int> topicIds) {
    if (_selectedTopicIds != topicIds) {
      _selectedTopicIds = topicIds;
      notifyListeners();
    }
  }

  void setShowLemmasWithoutTopic(bool show) {
    if (_showLemmasWithoutTopic != show) {
      _showLemmasWithoutTopic = show;
      notifyListeners();
    }
  }

  void setTotalConceptsWithoutTopic(int? count) {
    if (_totalConceptsWithoutTopic != count) {
      _totalConceptsWithoutTopic = count;
      notifyListeners();
    }
  }

  void setHasImages(bool has) {
    if (_hasImages != has) {
      _hasImages = has;
      notifyListeners();
    }
  }

  void setHasNoImages(bool has) {
    if (_hasNoImages != has) {
      _hasNoImages = has;
      notifyListeners();
    }
  }

  void setHasAudio(bool has) {
    if (_hasAudio != has) {
      _hasAudio = has;
      notifyListeners();
    }
  }

  void setHasNoAudio(bool has) {
    if (_hasNoAudio != has) {
      _hasNoAudio = has;
      notifyListeners();
    }
  }

  void setIsComplete(bool isComplete) {
    if (_isComplete != isComplete) {
      _isComplete = isComplete;
      notifyListeners();
    }
  }

  void setIsIncomplete(bool isIncomplete) {
    if (_isIncomplete != isIncomplete) {
      _isIncomplete = isIncomplete;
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
    Set<String>? learningStatus,
    Set<String>? cardKinds,
    Set<String>? wordTypes,
    Set<String>? learningScriptCodes,
  }) {
    bool hasChanges = false;

    if (topicIds != null && _selectedTopicIds != topicIds) {
      _selectedTopicIds = topicIds;
      hasChanges = true;
    }
    if (showLemmasWithoutTopic != null &&
        _showLemmasWithoutTopic != showLemmasWithoutTopic) {
      _showLemmasWithoutTopic = showLemmasWithoutTopic;
      hasChanges = true;
    }
    if (hasImages != null && _hasImages != hasImages) {
      _hasImages = hasImages;
      hasChanges = true;
    }
    if (hasNoImages != null && _hasNoImages != hasNoImages) {
      _hasNoImages = hasNoImages;
      hasChanges = true;
    }
    if (hasAudio != null && _hasAudio != hasAudio) {
      _hasAudio = hasAudio;
      hasChanges = true;
    }
    if (hasNoAudio != null && _hasNoAudio != hasNoAudio) {
      _hasNoAudio = hasNoAudio;
      hasChanges = true;
    }
    if (isComplete != null && _isComplete != isComplete) {
      _isComplete = isComplete;
      hasChanges = true;
    }
    if (isIncomplete != null && _isIncomplete != isIncomplete) {
      _isIncomplete = isIncomplete;
      hasChanges = true;
    }
    if (leitnerBins != null && _selectedLeitnerBins != leitnerBins) {
      _selectedLeitnerBins = leitnerBins;
      hasChanges = true;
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
      }
    }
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
      }
    }

    if (hasChanges) {
      notifyListeners();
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

    // Reset topic filter: all topic decks selected + include no-topic
    _selectedTopicIds = {};
    _showLemmasWithoutTopic = true;

    // Reset leitner bins: all bins (default range 1 to defaultMaxBinsForFilter)
    final user = _authProvider.currentUser;
    if (user != null) {
      _selectedLeitnerBins = Set<int>.from(
          List.generate(defaultMaxBinsForFilter, (index) => index + 1));
    }

    // Reset learning status: all statuses
    _selectedLearningStatus = Set.of(kAllLearningStatuses);
    _selectedCardKinds = Set.of(kAllCardKinds);
    _selectedWordTypes = Set.of(kAllConceptWordTypes);
    _selectedLearningScriptCodes = {};

    notifyListeners();
  }

  /// Empty list = no topic decks selected (API uses `topic_ids: ""` with
  /// [includeWithoutTopic] for no-topic-only). Non-empty = those decks only.
  List<int> getEffectiveTopicIds() => _selectedTopicIds.toList();

  String? getEffectiveLeitnerBinsForUser() {
    return getEffectiveLeitnerBins(defaultMaxBinsForFilter);
  }

  List<String>? getEffectiveLearningScriptCodes() {
    if (_selectedLearningScriptCodes.isEmpty) return null;
    final out = _selectedLearningScriptCodes.toList()..sort();
    return out;
  }
}
