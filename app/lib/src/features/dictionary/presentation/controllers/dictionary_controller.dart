import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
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

class _DictionaryCacheResult {
  final List<PairedDictionaryItem> items;
  final int page;
  final int total;
  final bool hasNext;
  final int? totalConceptsWithoutTopic;
  _DictionaryCacheResult({
    required this.items,
    required this.page,
    required this.total,
    required this.hasNext,
    this.totalConceptsWithoutTopic,
  });
}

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
  bool get sortReversed => _stateController.sortReversed;
  String getSortByParameter() => _stateController.getSortByParameter();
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
  int? get totalConceptsWithoutTopic => _filterController.totalConceptsWithoutTopic;
  bool get ownLemmasFilter => _filterController.ownLemmasFilter;
  
  // Filter getters - delegate to filter controller
  @override
  Set<int> get selectedTopicIds => _filterController.selectedTopicIds;
  Set<int>? get allAvailableTopicIds => _filterController.allAvailableTopicIds;
  @override
  bool get showLemmasWithoutTopic => _filterController.showLemmasWithoutTopic;
  @override
  Set<String> get selectedLearningStatus => _filterController.selectedLearningStatus;
  // Used for API params (getEffective*), not in filter sheet UI
  bool get hasImages => _filterController.hasImages;
  bool get hasNoImages => _filterController.hasNoImages;
  bool get hasAudio => _filterController.hasAudio;
  bool get hasNoAudio => _filterController.hasNoAudio;
  bool get isComplete => _filterController.isComplete;
  bool get isIncomplete => _filterController.isIncomplete;
  Set<int> get selectedLeitnerBins => _filterController.selectedLeitnerBins;
  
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
  
  void setTopicFilter(Set<int> topicIds) => _filterController.setTopicFilter(topicIds);
  void setShowLemmasWithoutTopic(bool show) => _filterController.setShowLemmasWithoutTopic(show);
  void setHasImages(bool has) => _filterController.setHasImages(has);
  void setHasNoImages(bool has) => _filterController.setHasNoImages(has);
  void setHasAudio(bool has) => _filterController.setHasAudio(has);
  void setHasNoAudio(bool has) => _filterController.setHasNoAudio(has);
  void setIsComplete(bool isComplete) => _filterController.setIsComplete(isComplete);
  void setIsIncomplete(bool isIncomplete) => _filterController.setIsIncomplete(isIncomplete);
  
  void setAllAvailableTopicIds(Set<int> topicIds) => _filterController.setAllAvailableTopicIds(topicIds);
  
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
  }) => _filterController.batchUpdateFilters(
    topicIds: topicIds,
    showLemmasWithoutTopic: showLemmasWithoutTopic,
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

  void setSortReversed(bool reversed) {
    _stateController.setSortReversed(reversed);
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
  
  List<int> getEffectiveTopicIds() => _filterController.getEffectiveTopicIds();
  String? getEffectiveLeitnerBinsForUser() => _filterController.getEffectiveLeitnerBinsForUser();
  int? getEffectiveHasImages() => _filterController.getEffectiveHasImages();
  int? getEffectiveHasAudio() => _filterController.getEffectiveHasAudio();
  int? getEffectiveIsComplete() => _filterController.getEffectiveIsComplete();
  String? getEffectiveLearningStatus() => _filterController.getEffectiveLearningStatus();
  
  // ============================================================================
  // Dictionary loading methods
  // ============================================================================
  
  Future<void> _loadUserAndDictionary({bool reset = false, bool showLoading = true, bool isRefresh = false}) async {
    final userId = _authProvider.currentUser?.id;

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
      // Initial load (cold start): try cache first; leave existing data untouched until we have new data
      final cached = await ApiResponseCache.instance.get('dictionary', userId);
      if (cached != null) {
        try {
          final result = _parseDictionaryResult(cached);
          if (result != null) {
            _stateController.setItems(result.items);
            _stateController.applySorting(_filterController.visibleLanguageCodes);
            _stateController.setPagination(result.page, result.total, result.hasNext);
            if (result.totalConceptsWithoutTopic != null) {
              _filterController.setTotalConceptsWithoutTopic(result.totalConceptsWithoutTopic);
            }
            _stateController.setLoading(false);
            _stateController.setErrorMessage(null);
            notifyListeners();
            _fetchDictionaryAndReplace(userId: userId);
            return;
          }
        } catch (_) {
          // Ignore cache parse errors; fall through to API load
        }
      }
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
        topicIds: _filterController.getEffectiveTopicIds(),
        includeWithoutTopic: _filterController.showLemmasWithoutTopic,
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
      _filterController.setTotalConceptsWithoutTopic(result['total_concepts_without_topic'] as int?);
      
      if (isRefresh) {
        _stateController.setRefreshing(false);
      } else if (showLoading) {
        _stateController.setLoading(false);
      }
      _stateController.setErrorMessage(null);
      await _writeDictionaryCache(userId, result);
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

  static _DictionaryCacheResult? _parseDictionaryResult(String cached) {
    try {
      final map = jsonDecode(cached) as Map<String, dynamic>?;
      if (map == null) return null;
      final itemsData = map['items'] as List<dynamic>?;
      final page = map['page'] as int?;
      final total = map['total'] as int?;
      final hasNext = map['has_next'] as bool?;
      if (itemsData == null || page == null || total == null || hasNext == null) return null;
      final items = itemsData
          .map((json) => PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();
      final totalConceptsWithoutTopic = map['total_concepts_without_topic'] as int?;
      return _DictionaryCacheResult(
        items: items,
        page: page,
        total: total,
        hasNext: hasNext,
        totalConceptsWithoutTopic: totalConceptsWithoutTopic,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _fetchDictionaryAndReplace({int? userId}) async {
    try {
      final result = await _dictionaryService.getDictionary(
        userId: _authProvider.currentUser?.id,
        page: 1,
        pageSize: DictionaryStateController.pageSize,
        sortBy: _stateController.getSortByParameter(),
        search: _searchController.searchQuery.trim().isNotEmpty ? _searchController.searchQuery.trim() : null,
        visibleLanguageCodes: _filterController.visibleLanguageCodes,
        topicIds: _filterController.getEffectiveTopicIds(),
        includeWithoutTopic: _filterController.showLemmasWithoutTopic,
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
      _filterController.setTotalConceptsWithoutTopic(result['total_concepts_without_topic'] as int?);
      _stateController.setErrorMessage(null);
      await _writeDictionaryCache(userId, result);
    } catch (_) {
      // Keep existing items
    }
    notifyListeners();
  }

  Future<void> _writeDictionaryCache(int? userId, Map<String, dynamic> result) async {
    try {
      final payload = jsonEncode({
        'items': result['items'],
        'page': result['page'],
        'total': result['total'],
        'has_next': result['has_next'],
        if (result['total_concepts_without_topic'] != null)
          'total_concepts_without_topic': result['total_concepts_without_topic'],
      });
      await ApiResponseCache.instance.set('dictionary', userId, payload);
    } catch (_) {}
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
        topicIds: _filterController.getEffectiveTopicIds(),
        includeWithoutTopic: _filterController.showLemmasWithoutTopic,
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
      final withoutTopic = result['total_concepts_without_topic'] as int?;
      if (withoutTopic != null) {
        _filterController.setTotalConceptsWithoutTopic(withoutTopic);
      }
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
      await _loadConceptCountTotal();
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

  void beginInitialization() => _filterController.beginInitialization();
  void endInitialization() => _filterController.endInitialization();

  void initialize() {
    _stateController.setSortOption(SortOption.timeCreatedRecentFirst);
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
        topicIds: _filterController.getEffectiveTopicIds(),
        includeWithoutTopic: _filterController.showLemmasWithoutTopic,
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
