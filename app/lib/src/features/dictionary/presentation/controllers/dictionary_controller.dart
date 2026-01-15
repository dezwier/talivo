import 'dart:async';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_filter_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_search_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_description_controller.dart';

// Re-export SortOption for backward compatibility
export 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart' show SortOption;

/// Main dictionary controller that coordinates between focused sub-controllers.
/// Maintains backward compatibility with existing DictionaryScreen.
class DictionaryController extends ChangeNotifier implements FilterState {
  final AuthProvider _authProvider;
  late final DictionaryStateController _stateController;
  late final DictionaryFilterController _filterController;
  final DictionarySearchController _searchController;
  final DictionaryDescriptionController _descriptionController;
  final DictionaryService _dictionaryService;
  
  String? _sourceLanguageCode;
  String? _targetLanguageCode;
  int? _previousUserId;
  
  DictionaryController(this._authProvider) 
    : _searchController = DictionarySearchController(),
      _descriptionController = DictionaryDescriptionController(),
      _dictionaryService = DictionaryService.instance {
    
    // Initialize state controller first
    _stateController = DictionaryStateController();
    
    // Then initialize filter controller with the same state controller instance
    _filterController = DictionaryFilterController(_authProvider, _stateController);
    
    // Set up filter controller callback
    _filterController.onFiltersChanged = () => _loadUserAndDictionary(reset: true, showLoading: false);
    
    // Listen to all sub-controllers
    _stateController.addListener(notifyListeners);
    _filterController.addListener(notifyListeners);
    _searchController.addListener(notifyListeners);
    _descriptionController.addListener(notifyListeners);
    
    // Initialize
    _previousUserId = _authProvider.currentUser?.id;
    _authProvider.addListener(_onAuthChanged);
    _updateUserDependentState();
  }
  
  void _onAuthChanged() {
    final previousUserId = _previousUserId;
    final currentUserId = _authProvider.currentUser?.id;
    
    _updateUserDependentState();
    
    if (previousUserId == null && currentUserId != null) {
      resetFiltersToDefault();
    }
    
    _previousUserId = currentUserId;
    notifyListeners();
  }
  
  void _updateUserDependentState() {
    final user = _authProvider.currentUser;
    if (user != null) {
      _sourceLanguageCode = user.langNative;
      _targetLanguageCode = user.langLearning;
    } else {
      _sourceLanguageCode = 'en';
      _targetLanguageCode = null;
    }
  }
  
  @override
  void dispose() {
    _authProvider.removeListener(_onAuthChanged);
    _stateController.removeListener(notifyListeners);
    _filterController.removeListener(notifyListeners);
    _searchController.removeListener(notifyListeners);
    _descriptionController.removeListener(notifyListeners);
    _stateController.dispose();
    _filterController.dispose();
    _searchController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }
  
  // ============================================================================
  // Getters - delegate to sub-controllers
  // ============================================================================
  
  User? get currentUser => _authProvider.currentUser;
  List<PairedDictionaryItem> get pairedItems => _stateController.pairedItems;
  bool get isLoading => _stateController.isLoading;
  bool get isRefreshing => _stateController.isRefreshing;
  bool get isLoadingMore => _stateController.isLoadingMore;
  String? get errorMessage => _stateController.errorMessage;
  String? get sourceLanguageCode => _sourceLanguageCode;
  String? get targetLanguageCode => _targetLanguageCode;
  int get totalItems => _stateController.totalItems;
  SortOption get sortOption => _stateController.sortOption;
  bool get hasNextPage => _stateController.hasNextPage;
  
  // Description generation getters
  bool get isGeneratingDescriptions => _descriptionController.isGeneratingDescriptions;
  String? get descriptionStatus => _descriptionController.descriptionStatus;
  Map<String, dynamic>? get descriptionProgress => _descriptionController.descriptionProgress;
  String? get descriptionTaskId => _descriptionController.descriptionTaskId;
  
  // Search getters
  String get searchQuery => _searchController.searchQuery;
  
  // Language filter getters
  List<String> get languageCodes => _filterController.languageCodes;
  List<String> get visibleLanguageCodes => _filterController.visibleLanguageCodes;
  int? get totalConceptCount => _filterController.totalConceptCount;
  bool get ownLemmasFilter => _filterController.ownLemmasFilter;
  
  // Filter getters - delegate to filter controller
  @override
  bool get includeLemmas => _filterController.includeLemmas;
  @override
  bool get includePhrases => _filterController.includePhrases;
  @override
  bool get hasImages => _filterController.hasImages;
  @override
  bool get hasNoImages => _filterController.hasNoImages;
  @override
  bool get hasAudio => _filterController.hasAudio;
  @override
  bool get hasNoAudio => _filterController.hasNoAudio;
  @override
  bool get isComplete => _filterController.isComplete;
  @override
  bool get isIncomplete => _filterController.isIncomplete;
  @override
  Set<int> get selectedTopicIds => _filterController.selectedTopicIds;
  Set<int>? get allAvailableTopicIds => _filterController.allAvailableTopicIds;
  @override
  bool get showLemmasWithoutTopic => _filterController.showLemmasWithoutTopic;
  @override
  Set<String> get selectedLevels => _filterController.selectedLevels;
  @override
  Set<String> get selectedPartOfSpeech => _filterController.selectedPartOfSpeech;
  @override
  Set<int> get selectedLeitnerBins => _filterController.selectedLeitnerBins;
  @override
  Set<String> get selectedLearningStatus => _filterController.selectedLearningStatus;
  
  // Filtered items
  List<PairedDictionaryItem> get filteredItems => _stateController.pairedItems;
  
  // ============================================================================
  // Setters - delegate to sub-controllers
  // ============================================================================
  
  void setLanguageCodes(List<String> languageCodes) {
    _filterController.setLanguageCodes(languageCodes);
    if (_searchController.searchQuery.trim().isNotEmpty) {
      _loadUserAndDictionary(reset: true, showLoading: false);
    }
  }
  
  void setVisibleLanguageCodes(List<String> visibleLanguageCodes) {
    _filterController.setVisibleLanguageCodes(visibleLanguageCodes);
  }
  
  void setIncludeLemmas(bool include) => _filterController.setIncludeLemmas(include);
  void setIncludePhrases(bool include) => _filterController.setIncludePhrases(include);
  void setTopicFilter(Set<int> topicIds) => _filterController.setTopicFilter(topicIds);
  void setLevelFilter(Set<String> levels) => _filterController.setLevelFilter(levels);
  void setPartOfSpeechFilter(Set<String> partOfSpeech) => _filterController.setPartOfSpeechFilter(partOfSpeech);
  void setShowLemmasWithoutTopic(bool show) => _filterController.setShowLemmasWithoutTopic(show);
  void setHasImages(bool has) => _filterController.setHasImages(has);
  void setHasNoImages(bool has) => _filterController.setHasNoImages(has);
  void setHasAudio(bool has) => _filterController.setHasAudio(has);
  void setHasNoAudio(bool has) => _filterController.setHasNoAudio(has);
  void setIsComplete(bool isComplete) => _filterController.setIsComplete(isComplete);
  void setIsIncomplete(bool isIncomplete) => _filterController.setIsIncomplete(isIncomplete);
  
  void setAllAvailableTopicIds(Set<int> topicIds) => _filterController.setAllAvailableTopicIds(topicIds);
  void setAvailableBins(List<int> bins) => _filterController.setAvailableBins(bins);
  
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
  }) => _filterController.batchUpdateFilters(
    topicIds: topicIds,
    showLemmasWithoutTopic: showLemmasWithoutTopic,
    levels: levels,
    partOfSpeech: partOfSpeech,
    includeLemmas: includeLemmas,
    includePhrases: includePhrases,
    hasImages: hasImages,
    hasNoImages: hasNoImages,
    hasAudio: hasAudio,
    hasNoAudio: hasNoAudio,
    isComplete: isComplete,
    isIncomplete: isIncomplete,
    leitnerBins: leitnerBins,
    learningStatus: learningStatus,
  );
  
  void resetFiltersToDefault() => _filterController.resetFiltersToDefault();
  
  void setSortOption(SortOption option, {String? firstVisibleLanguage}) {
    _stateController.setSortOption(option, firstVisibleLanguage: firstVisibleLanguage);
    _loadUserAndDictionary(reset: true);
  }
  
  void setSearchQuery(String query) {
    _searchController.setSearchQuery(query, onSearch: () {
      if (query.trim().isEmpty) {
        _loadUserAndDictionary(reset: true, showLoading: false);
      } else {
        _performSearch();
      }
    });
    notifyListeners();
  }
  
  // ============================================================================
  // Effective filter methods - delegate to filter controller
  // ============================================================================
  
  List<int>? getEffectiveTopicIds() => _filterController.getEffectiveTopicIds();
  String? getEffectiveLeitnerBinsForUser() => _filterController.getEffectiveLeitnerBinsForUser();
  List<String>? getEffectiveLevels() => _filterController.getEffectiveLevels();
  List<String>? getEffectivePartOfSpeech() => _filterController.getEffectivePartOfSpeech();
  int? getEffectiveHasImages() => _filterController.getEffectiveHasImages();
  int? getEffectiveHasAudio() => _filterController.getEffectiveHasAudio();
  int? getEffectiveIsComplete() => _filterController.getEffectiveIsComplete();
  String? getEffectiveLearningStatus() => _filterController.getEffectiveLearningStatus();
  
  // ============================================================================
  // Dictionary loading methods
  // ============================================================================
  
  Future<void> _loadUserAndDictionary({bool reset = false, bool showLoading = true, bool isRefresh = false}) async {
    if (isRefresh) {
      _stateController.setRefreshing(true);
      _stateController.setErrorMessage(null);
      _stateController.resetPagination();
      notifyListeners();
    } else if (reset) {
      if (showLoading) {
        _stateController.setLoading(true);
      }
      _stateController.setErrorMessage(null);
      _stateController.resetPagination();
      if (showLoading) {
        _stateController.clearItems();
      }
      notifyListeners();
    } else {
      if (showLoading) {
        _stateController.setLoading(true);
      }
      _stateController.setErrorMessage(null);
      notifyListeners();
    }

    try {
      final previousUserId = _authProvider.currentUser?.id;
      _updateUserDependentState();
      
      final currentUserId = _authProvider.currentUser?.id;
      if (previousUserId != currentUserId) {
        _loadConceptCountTotal();
      }

      final result = await _dictionaryService.getDictionary(
        userId: _authProvider.currentUser?.id,
        page: 1,
        pageSize: DictionaryStateController.pageSize,
        sortBy: _stateController.getSortByParameter(),
        search: _searchController.searchQuery.trim().isNotEmpty ? _searchController.searchQuery.trim() : null,
        visibleLanguageCodes: _filterController.visibleLanguageCodes,
        includeLemmas: _filterController.includeLemmas,
        includePhrases: _filterController.includePhrases,
        topicIds: _filterController.getEffectiveTopicIds(),
        includeWithoutTopic: _filterController.showLemmasWithoutTopic,
        levels: _filterController.getEffectiveLevels(),
        partOfSpeech: _filterController.getEffectivePartOfSpeech(),
        hasImages: _filterController.getEffectiveHasImages(),
        hasAudio: _filterController.getEffectiveHasAudio(),
        isComplete: _filterController.getEffectiveIsComplete(),
        leitnerBins: _filterController.getEffectiveLeitnerBinsForUser(),
        learningStatus: _filterController.getEffectiveLearningStatus(),
      );

      final List<dynamic> itemsData = result['items'] as List<dynamic>;
      final items = itemsData
          .map((json) => PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();
      
      _stateController.setItems(items);
      _stateController.applySorting(_filterController.visibleLanguageCodes);
      _stateController.setPagination(
        result['page'] as int,
        result['total'] as int,
        result['has_next'] as bool,
      );
      
      if (isRefresh) {
        _stateController.setRefreshing(false);
      } else if (showLoading) {
        _stateController.setLoading(false);
      }
      _stateController.setErrorMessage(null);
    } catch (e) {
      _stateController.setErrorMessage('Error loading dictionary: ${e.toString()}');
      if (isRefresh) {
        _stateController.setRefreshing(false);
      } else if (showLoading) {
        _stateController.setLoading(false);
      }
    }
    notifyListeners();
  }

  Future<void> loadMoreDictionary() async {
    if (_stateController.isLoadingMore || !_stateController.hasNextPage) {
      return;
    }

    _stateController.setLoadingMore(true);
    notifyListeners();

    try {
      final nextPage = _stateController.currentPage + 1;
      final result = await _dictionaryService.getDictionary(
        userId: _authProvider.currentUser?.id,
        page: nextPage,
        pageSize: DictionaryStateController.pageSize,
        sortBy: _stateController.getSortByParameter(),
        search: _searchController.searchQuery.trim().isNotEmpty ? _searchController.searchQuery.trim() : null,
        visibleLanguageCodes: _filterController.visibleLanguageCodes,
        includeLemmas: _filterController.includeLemmas,
        includePhrases: _filterController.includePhrases,
        topicIds: _filterController.getEffectiveTopicIds(),
        includeWithoutTopic: _filterController.showLemmasWithoutTopic,
        levels: _filterController.getEffectiveLevels(),
        partOfSpeech: _filterController.getEffectivePartOfSpeech(),
        hasImages: _filterController.getEffectiveHasImages(),
        hasAudio: _filterController.getEffectiveHasAudio(),
        isComplete: _filterController.getEffectiveIsComplete(),
        leitnerBins: _filterController.getEffectiveLeitnerBinsForUser(),
        learningStatus: _filterController.getEffectiveLearningStatus(),
      );

      final List<dynamic> itemsData = result['items'] as List<dynamic>;
      final newItems = itemsData
          .map((json) => PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();
      
      _stateController.addItems(newItems);
      _stateController.applySorting(_filterController.visibleLanguageCodes);
      _stateController.setPagination(
        result['page'] as int,
        result['total'] as int,
        result['has_next'] as bool,
      );
      _stateController.setLoadingMore(false);
    } catch (e) {
      _stateController.setLoadingMore(false);
      _stateController.setErrorMessage('Error loading more dictionary: ${e.toString()}');
    }
    notifyListeners();
  }

  Future<bool> deleteItem(PairedDictionaryItem item) async {
    try {
      await _dictionaryService.deleteConcept(conceptId: item.conceptId);
      await _loadUserAndDictionary(reset: true);
      return true;
    } catch (e) {
      _stateController.setErrorMessage('Error deleting translation: ${e.toString()}');
      notifyListeners();
      return false;
    }
  }

  Future<void> refresh() async {
    await _loadConceptCountTotal();
    return _loadUserAndDictionary(reset: true, isRefresh: true);
  }

  void initialize() {
    // Set initial sort option based on lemmas/phrases selection
    if (_filterController.includeLemmas && !_filterController.includePhrases) {
      final firstVisibleLanguage = _filterController.visibleLanguageCodes.isNotEmpty 
          ? _filterController.visibleLanguageCodes.first 
          : null;
      _stateController.setSortOption(SortOption.alphabetical, firstVisibleLanguage: firstVisibleLanguage);
    } else if (_filterController.includePhrases) {
      _stateController.setSortOption(SortOption.timeCreatedRecentFirst);
    }
    _loadConceptCountTotal();
    _loadUserAndDictionary();
  }
  
  Future<void> _loadConceptCountTotal() async {
    try {
      final count = await _dictionaryService.getConceptCountTotal(userId: _authProvider.currentUser?.id);
      _filterController.setTotalConceptCount(count);
    } catch (e) {
      print('Error loading total concept count: $e');
    }
  }

  Future<bool> startGenerateDescriptions() async {
    if (_descriptionController.isGeneratingDescriptions || _authProvider.currentUser == null) {
      return false;
    }

    try {
      final result = await _dictionaryService.startGenerateDescriptions(
        userId: _authProvider.currentUser!.id,
      );

      _descriptionController.startGeneration(
        result['task_id'] as String,
        {
          'total_concepts': result['total_concepts'] as int,
          'processed': 0,
          'cards_updated': 0,
        },
      );
      
      // Start polling for status
      _descriptionController.startPolling(
        pollFunction: () async {
          if (_descriptionController.descriptionTaskId == null) {
            return {'status': 'failed', 'progress': null};
          }
          return await _dictionaryService.getDescriptionGenerationStatus(
            taskId: _descriptionController.descriptionTaskId!,
          );
        },
        onComplete: () => _loadUserAndDictionary(reset: true),
      );
      
      return true;
    } catch (e) {
      _stateController.setErrorMessage('Error starting description generation: ${e.toString()}');
      notifyListeners();
      return false;
    }
  }
  
  Future<void> _performSearch() async {
    _stateController.setErrorMessage(null);
    notifyListeners();
    
    try {
      final result = await _dictionaryService.getDictionary(
        userId: _authProvider.currentUser?.id,
        page: 1,
        pageSize: DictionaryStateController.pageSize,
        sortBy: _stateController.getSortByParameter(),
        search: _searchController.searchQuery.trim(),
        visibleLanguageCodes: _filterController.visibleLanguageCodes,
        includeLemmas: _filterController.includeLemmas,
        includePhrases: _filterController.includePhrases,
        topicIds: _filterController.getEffectiveTopicIds(),
        includeWithoutTopic: _filterController.showLemmasWithoutTopic,
        levels: _filterController.getEffectiveLevels(),
        partOfSpeech: _filterController.getEffectivePartOfSpeech(),
        hasImages: _filterController.getEffectiveHasImages(),
        hasAudio: _filterController.getEffectiveHasAudio(),
        isComplete: _filterController.getEffectiveIsComplete(),
        leitnerBins: _filterController.getEffectiveLeitnerBinsForUser(),
        learningStatus: _filterController.getEffectiveLearningStatus(),
      );
      
      final List<dynamic> itemsData = result['items'] as List<dynamic>;
      final items = itemsData
          .map((json) => PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();
      
      _stateController.setItems(items);
      _stateController.applySorting(_filterController.visibleLanguageCodes);
      _stateController.setPagination(
        result['page'] as int,
        result['total'] as int,
        result['has_next'] as bool,
      );
      _stateController.setErrorMessage(null);
    } catch (e) {
      _stateController.setErrorMessage('Error searching dictionary: ${e.toString()}');
    }
    notifyListeners();
  }
}
