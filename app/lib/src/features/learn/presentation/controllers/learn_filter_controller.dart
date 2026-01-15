import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/domain/base_filter_state.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Controller for managing learn filter state and logic.
class LearnFilterController extends ChangeNotifier with BaseFilterStateMixin implements FilterState {
  final AuthProvider _authProvider;
  
  // Lemmas/Phrases filter state
  bool _includeLemmas = false; // Include lemmas (is_phrase is false)
  bool _includePhrases = true; // Include phrases (is_phrase is true)
  
  // Include with filter state
  bool _hasImages = true; // Show concepts with images (default: true, means exclude missing images)
  bool _hasNoImages = true; // Show concepts without images
  bool _hasAudio = true; // Show concepts with audio (default: true, means exclude missing audio)
  bool _hasNoAudio = true; // Show concepts without audio
  bool _isComplete = true; // Show complete concepts (default: true, means exclude incomplete)
  bool _isIncomplete = true; // Show incomplete concepts
  
  // Topic, level, and POS filter state
  Set<int> _selectedTopicIds = {}; // Selected topic IDs (empty means all topics) - will be set to all topics when loaded
  bool _showLemmasWithoutTopic = true; // Show concepts without a topic (topic_id is null) - default: true
  Set<String> _selectedLevels = {'A1', 'A2', 'B1', 'B2', 'C1', 'C2'}; // Selected CEFR levels (default: all selected)
  Set<String> _selectedPartOfSpeech = {
    'Noun', 'Verb', 'Adjective', 'Adverb', 'Pronoun', 'Preposition', 
    'Conjunction', 'Determiner / Article', 'Interjection', 'Numeral'
  }; // Selected part of speech values (default: all selected)
  Set<int> _selectedLeitnerBins = {}; // Will be populated with available bins
  Set<String> _selectedLearningStatus = {'new', 'due', 'learned'}; // All enabled by default
  List<int> _availableBins = []; // Available bins from Leitner distribution
  
  // Implement FilterState interface getters
  @override
  bool get includeLemmas => _includeLemmas;
  @override
  bool get includePhrases => _includePhrases;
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
  Set<int> get selectedTopicIds => _selectedTopicIds;
  @override
  bool get showLemmasWithoutTopic => _showLemmasWithoutTopic;
  @override
  Set<String> get selectedLevels => _selectedLevels;
  @override
  Set<String> get selectedPartOfSpeech => _selectedPartOfSpeech;
  @override
  Set<int> get selectedLeitnerBins => _selectedLeitnerBins;
  @override
  Set<String> get selectedLearningStatus => _selectedLearningStatus;
  
  LearnFilterController(this._authProvider) {
    _authProvider.addListener(_onAuthChanged);
    _updateUserDependentState();
  }
  
  void _onAuthChanged() {
    _updateUserDependentState();
    notifyListeners();
  }
  
  void _updateUserDependentState() {
    final user = _authProvider.currentUser;
    if (user != null) {
      // Initialize all bins by default if empty
      if (_selectedLeitnerBins.isEmpty) {
        final maxBins = user.leitnerMaxBins;
        _selectedLeitnerBins = Set<int>.from(List.generate(maxBins, (index) => index + 1));
      }
    }
  }
  
  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    super.dispose();
  }
  
  // Setters
  void setIncludeLemmas(bool include) {
    if (_includeLemmas != include) {
      _includeLemmas = include;
      notifyListeners();
    }
  }
  
  void setIncludePhrases(bool include) {
    if (_includePhrases != include) {
      _includePhrases = include;
      notifyListeners();
    }
  }
  
  void setTopicFilter(Set<int> topicIds) {
    if (_selectedTopicIds != topicIds) {
      _selectedTopicIds = topicIds;
      notifyListeners();
    }
  }
  
  void setLevelFilter(Set<String> levels) {
    if (_selectedLevels != levels) {
      _selectedLevels = levels;
      notifyListeners();
    }
  }
  
  void setPartOfSpeechFilter(Set<String> partOfSpeech) {
    if (_selectedPartOfSpeech != partOfSpeech) {
      _selectedPartOfSpeech = partOfSpeech;
      notifyListeners();
    }
  }
  
  void setShowLemmasWithoutTopic(bool show) {
    if (_showLemmasWithoutTopic != show) {
      _showLemmasWithoutTopic = show;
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
  
  void setAvailableBins(List<int> bins) {
    _availableBins = bins;
    // If selected bins is empty, initialize with all bins (1 to maxBins)
    if (_selectedLeitnerBins.isEmpty) {
      final maxBins = _authProvider.currentUser?.leitnerMaxBins ?? 7;
      _selectedLeitnerBins = Set<int>.from(List.generate(maxBins, (index) => index + 1));
    }
  }
  
  void batchUpdateFilters({
    Set<int>? topicIds,
    bool? showLemmasWithoutTopic,
    Set<String>? levels,
    Set<String>? partOfSpeech,
    bool? includeLemmas,
    bool? includePhrases,
    bool? hasImages,
    bool? hasNoImages,
    bool? hasAudio,
    bool? hasNoAudio,
    bool? isComplete,
    bool? isIncomplete,
    Set<int>? leitnerBins,
    Set<String>? learningStatus,
  }) {
    bool hasChanges = false;
    
    if (topicIds != null && _selectedTopicIds != topicIds) {
      _selectedTopicIds = topicIds;
      hasChanges = true;
    }
    if (showLemmasWithoutTopic != null && _showLemmasWithoutTopic != showLemmasWithoutTopic) {
      _showLemmasWithoutTopic = showLemmasWithoutTopic;
      hasChanges = true;
    }
    if (levels != null && _selectedLevels != levels) {
      _selectedLevels = levels;
      hasChanges = true;
    }
    if (partOfSpeech != null && _selectedPartOfSpeech != partOfSpeech) {
      _selectedPartOfSpeech = partOfSpeech;
      hasChanges = true;
    }
    if (includeLemmas != null && _includeLemmas != includeLemmas) {
      _includeLemmas = includeLemmas;
      hasChanges = true;
    }
    if (includePhrases != null && _includePhrases != includePhrases) {
      _includePhrases = includePhrases;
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
      bool setsAreDifferent = _selectedLearningStatus.length != learningStatus.length;
      if (!setsAreDifferent) {
        setsAreDifferent = !_selectedLearningStatus.containsAll(learningStatus) || 
                          !learningStatus.containsAll(_selectedLearningStatus);
      }
      if (setsAreDifferent) {
        _selectedLearningStatus = Set<String>.from(learningStatus);
        hasChanges = true;
      }
    }
    
    if (hasChanges) {
      notifyListeners();
    }
  }
  
  void resetFiltersToDefault() {
    // Reset lemmas/phrases: lemmas off, phrases on
    _includeLemmas = false;
    _includePhrases = true;
    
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
    
    // Reset level filter: all levels
    _selectedLevels = {'A1', 'A2', 'B1', 'B2', 'C1', 'C2'};
    
    // Reset part of speech filter: all POS
    _selectedPartOfSpeech = {
      'Noun', 'Verb', 'Adjective', 'Adverb', 'Pronoun', 'Preposition', 
      'Conjunction', 'Determiner / Article', 'Interjection', 'Numeral'
    };
    
    // Reset leitner bins: all bins (will be set based on user's maxBins)
    final user = _authProvider.currentUser;
    if (user != null) {
      final maxBins = user.leitnerMaxBins;
      _selectedLeitnerBins = Set<int>.from(List.generate(maxBins, (index) => index + 1));
    }
    
    // Reset learning status: all statuses
    _selectedLearningStatus = {'new', 'due', 'learned'};
    
    notifyListeners();
  }
  
  List<int>? getEffectiveTopicIds() {
    if (_selectedTopicIds.isEmpty) {
      return null;
    }
    return _selectedTopicIds.toList();
  }
  
  String? getEffectiveLeitnerBinsForUser() {
    final maxBins = _authProvider.currentUser?.leitnerMaxBins ?? 7;
    return getEffectiveLeitnerBins(maxBins);
  }
}
