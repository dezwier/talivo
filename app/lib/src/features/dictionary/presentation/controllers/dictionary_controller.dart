import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_local_concept_sync.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_sort_language.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_filter_controller.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_search_controller.dart';

/// Main dictionary controller that coordinates between focused sub-controllers.
/// Maintains backward compatibility with existing DictionaryScreen.
class DictionaryController extends ChangeNotifier implements FilterState {
  final AuthProvider _authProvider;
  late final DictionaryStateController _stateController;
  late final DictionaryFilterController _filterController;
  final DictionarySearchController _searchController;
  final DictionaryService _dictionaryService;

  String? _sourceLanguageCode;
  String? _targetLanguageCode;
  int? _previousUserId;
  List<PairedDictionaryItem> _optimisticRowsToRestore = [];

  DictionaryController(this._authProvider)
      : _searchController = DictionarySearchController(),
        _dictionaryService = DictionaryService.instance {
    _stateController = DictionaryStateController();

    _filterController = DictionaryFilterController(_authProvider);

    _filterController.onFiltersChanged =
        () => _loadUserAndDictionary(reset: true, showLoading: false);

    _stateController.addListener(notifyListeners);
    _filterController.addListener(notifyListeners);
    _searchController.addListener(notifyListeners);

    // Initialize
    _previousUserId = _authProvider.currentUser?.id;
    _authProvider.addListener(_onAuthChanged);
    _updateUserDependentState();
  }

  void _onAuthChanged() {
    final previousUserId = _previousUserId;
    final currentUserId = _authProvider.currentUser?.id;
    final previousNative = _sourceLanguageCode;
    final previousLearning = _targetLanguageCode;

    _updateUserDependentState();

    if (previousUserId == null && currentUserId != null) {
      beginInitialization();
      resetFiltersToDefault();
      endInitialization();
    }
    _previousUserId = currentUserId;

    final userIdChanged = previousUserId != currentUserId;
    final languageOnlyChange = !userIdChanged &&
        currentUserId != null &&
        (previousNative != _sourceLanguageCode ||
            previousLearning != _targetLanguageCode);
    // Same-user language changes: [DictionaryScreenState] runs one refresh;
    // skip notify here so cards stay frozen until that load finishes.
    if (!languageOnlyChange) {
      notifyListeners();
    }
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
    _stateController.dispose();
    _filterController.dispose();
    _searchController.dispose();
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
  String getSortByParameter() => _stateController.getSortByParameter();
  bool get hasNextPage => _stateController.hasNextPage;

  // Search getters
  String get searchQuery => _searchController.searchQuery;

  // Language filter getters
  List<String> get languageCodes => _filterController.languageCodes;
  List<String> get visibleLanguageCodes =>
      _filterController.visibleLanguageCodes;

  /// Visible languages for API / sorting. Never empty when the user has
  /// native/learning set — empty visible codes make the API return lemmas in
  /// every language, which Cards then flashes as mixed prior learning languages.
  List<String> get requestVisibleLanguageCodes {
    final fromFilter = _filterController.visibleLanguageCodes
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList(growable: false);
    if (fromFilter.isNotEmpty) return fromFilter;
    final out = <String>[];
    final src = _sourceLanguageCode?.trim();
    final tgt = _targetLanguageCode?.trim();
    if (src != null && src.isNotEmpty) out.add(src);
    if (tgt != null && tgt.isNotEmpty && tgt != src) out.add(tgt);
    return out;
  }

  String get _dictionaryCacheName {
    final learning = (_targetLanguageCode ?? '').trim().toLowerCase();
    final native = (_sourceLanguageCode ?? '').trim().toLowerCase();
    if (learning.isEmpty && native.isEmpty) return 'dictionary';
    return 'dictionary_${native}_$learning';
  }

  int? get totalConceptCount => _filterController.totalConceptCount;
  int? get totalConceptsWithoutTopic =>
      _filterController.totalConceptsWithoutTopic;
  bool get ownLemmasFilter => _filterController.ownLemmasFilter;

  // Filter getters - delegate to filter controller
  @override
  Set<int> get selectedTopicIds => _filterController.selectedTopicIds;
  Set<int>? get allAvailableTopicIds => _filterController.allAvailableTopicIds;
  @override
  bool get showLemmasWithoutTopic => _filterController.showLemmasWithoutTopic;
  @override
  Set<String> get selectedLearningStatus =>
      _filterController.selectedLearningStatus;
  // Used for API params (getEffective*), not in filter sheet UI
  bool get hasImages => _filterController.hasImages;
  bool get hasNoImages => _filterController.hasNoImages;
  bool get hasAudio => _filterController.hasAudio;
  bool get hasNoAudio => _filterController.hasNoAudio;
  bool get isComplete => _filterController.isComplete;
  bool get isIncomplete => _filterController.isIncomplete;
  Set<int> get selectedLeitnerBins => _filterController.selectedLeitnerBins;
  Set<String> get selectedLearningScriptCodes =>
      _filterController.selectedLearningScriptCodes;

  // Filtered items
  List<PairedDictionaryItem> get filteredItems => _stateController.pairedItems;

  // ============================================================================
  // Setters - delegate to sub-controllers
  // ============================================================================

  void setLanguageCodes(
    List<String> languageCodes, {
    bool triggerSearchReload = true,
  }) {
    _filterController.setLanguageCodes(languageCodes);
    if (triggerSearchReload &&
        _searchController.searchQuery.trim().isNotEmpty) {
      _loadUserAndDictionary(reset: true, showLoading: false);
    }
  }

  void setVisibleLanguageCodes(List<String> visibleLanguageCodes) {
    _filterController.setVisibleLanguageCodes(visibleLanguageCodes);
  }

  void setTopicFilter(Set<int> topicIds) =>
      _filterController.setTopicFilter(topicIds);

  /// Enables topic / no-topic filter chips for a concept's deck assignment.
  bool enableFiltersForConceptTopics({
    required Set<int> topicIds,
    required bool hasNoTopic,
  }) =>
      _filterController.enableFiltersForConceptTopics(
        topicIds: topicIds,
        hasNoTopic: hasNoTopic,
      );

  bool absorbNewlyIntroducedTopicIds(
    Set<int> allTopicIds, {
    Set<int>? previouslyAvailable,
  }) =>
      _filterController.absorbNewlyIntroducedTopicIds(
        allTopicIds,
        previouslyAvailable: previouslyAvailable,
      );
  void setShowLemmasWithoutTopic(bool show) =>
      _filterController.setShowLemmasWithoutTopic(show);
  void setHasImages(bool has) => _filterController.setHasImages(has);
  void setHasNoImages(bool has) => _filterController.setHasNoImages(has);
  void setHasAudio(bool has) => _filterController.setHasAudio(has);
  void setHasNoAudio(bool has) => _filterController.setHasNoAudio(has);
  void setIsComplete(bool isComplete) =>
      _filterController.setIsComplete(isComplete);
  void setIsIncomplete(bool isIncomplete) =>
      _filterController.setIsIncomplete(isIncomplete);

  void setAllAvailableTopicIds(Set<int> topicIds) =>
      _filterController.setAllAvailableTopicIds(topicIds);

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
  }) =>
      _filterController.batchUpdateFilters(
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
        learningScriptCodes: learningScriptCodes,
      );

  void resetFiltersToDefault() => _filterController.resetFiltersToDefault();

  void setSortOption(SortOption option) {
    _stateController.setSortOption(option);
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
  String? getEffectiveLeitnerBinsForUser() =>
      _filterController.getEffectiveLeitnerBinsForUser();
  int? getEffectiveHasImages() => _filterController.getEffectiveHasImages();
  int? getEffectiveHasAudio() => _filterController.getEffectiveHasAudio();
  int? getEffectiveIsComplete() => _filterController.getEffectiveIsComplete();
  String? getEffectiveLearningStatus() =>
      _filterController.getEffectiveLearningStatus();
  List<String>? getEffectiveLearningScriptCodes() =>
      _filterController.getEffectiveLearningScriptCodes();

  // ============================================================================
  // Dictionary loading methods
  // ============================================================================

  void _applyDictionaryPayload(Map<String, dynamic> payload) {
    final List<dynamic> itemsData =
        payload['items'] as List<dynamic>? ?? <dynamic>[];
    final items = itemsData
        .map((json) =>
            PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
        .toList();

    _optimisticRowsToRestore = [];

    _stateController.setItems(items);
    _stateController.applySorting(
      requestVisibleLanguageCodes,
      sourceLanguageCode: _sourceLanguageCode,
      targetLanguageCode: _targetLanguageCode,
    );
    _stateController.setPagination(
      payload['page'] as int? ?? 1,
      payload['total'] as int? ?? items.length,
      payload['has_next'] as bool? ?? false,
    );
    _filterController.setTotalConceptsWithoutTopic(
        payload['total_concepts_without_topic'] as int?);
  }

  Future<bool> _hydrateFromDictionaryCache(int? userId) async {
    final cachedPayload =
        await ApiResponseCache.instance.get(_dictionaryCacheName, userId);
    if (cachedPayload == null || cachedPayload.isEmpty) {
      return false;
    }
    try {
      final decoded = jsonDecode(cachedPayload) as Map<String, dynamic>?;
      if (decoded == null || decoded.isEmpty) return false;
      final cachedLearning =
          (decoded['lang_learning'] as String?)?.trim().toLowerCase() ?? '';
      final cachedNative =
          (decoded['lang_native'] as String?)?.trim().toLowerCase() ?? '';
      final currentLearning = (_targetLanguageCode ?? '').trim().toLowerCase();
      final currentNative = (_sourceLanguageCode ?? '').trim().toLowerCase();
      // Reject legacy unscoped payloads and any pair that is not current.
      if (cachedLearning != currentLearning || cachedNative != currentNative) {
        return false;
      }
      _applyDictionaryPayload(decoded);
      _stateController.setLoading(false);
      _stateController.setRefreshing(false);
      _stateController.setErrorMessage(null);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadUserAndDictionary(
      {bool reset = false,
      bool showLoading = true,
      bool isRefresh = false,
      void Function()? onComplete}) async {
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
      // Initial load (cold start): show loading; cached content may replace it.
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

      var didCompleteFromCache = false;
      if (!isRefresh &&
          !reset &&
          showLoading &&
          _searchController.searchQuery.trim().isEmpty) {
        final hydrated = await _hydrateFromDictionaryCache(userId);
        if (hydrated) {
          didCompleteFromCache = true;
          onComplete?.call();
          notifyListeners();
          // For initial startup we keep cached cards stable and avoid an
          // automatic background replacement fetch.
          return;
        }
      }

      final result = await _dictionaryService.getDictionary(
        userId: _authProvider.currentUser?.id,
        page: 1,
        pageSize: DictionaryStateController.pageSize,
        sortBy: _stateController.getSortByParameter(),
        alphabeticalSortLanguage: _alphabeticalSortLanguageForRequest(),
        search: _searchController.searchQuery.trim().isNotEmpty
            ? _searchController.searchQuery.trim()
            : null,
        visibleLanguageCodes: requestVisibleLanguageCodes,
        topicIds: _filterController.getEffectiveTopicIds(),
        includeWithoutTopic: _filterController.showLemmasWithoutTopic,
        hasImages: _filterController.getEffectiveHasImages(),
        hasAudio: _filterController.getEffectiveHasAudio(),
        isComplete: _filterController.getEffectiveIsComplete(),
        leitnerBins: _filterController.getEffectiveLeitnerBinsForUser(),
        learningStatus: _filterController.getEffectiveLearningStatus(),
      );

      _applyDictionaryPayload(result);

      if (isRefresh) {
        _stateController.setRefreshing(false);
      } else if (showLoading) {
        _stateController.setLoading(false);
      }
      _stateController.setErrorMessage(null);
      await _writeDictionaryCache(userId, result);
      if (!didCompleteFromCache) {
        onComplete?.call();
      }
    } catch (e) {
      _stateController
          .setErrorMessage('Error loading dictionary: ${e.toString()}');
      if (isRefresh) {
        _stateController.setRefreshing(false);
      } else if (showLoading) {
        _stateController.setLoading(false);
      }
      onComplete?.call();
    }
    notifyListeners();
  }

  /// Lemma language for alphabetical ordering on the API (same as card front).
  String? get sortLemmaLanguageForApiRequest =>
      _alphabeticalSortLanguageForRequest();

  /// Lemma language the API should use for alphabetical lemma ordering (card front).
  String? _alphabeticalSortLanguageForRequest() {
    if (_stateController.sortOption != SortOption.alphabetical) {
      return null;
    }
    return frontFaceLanguageForAlphabeticalSort(
      visibleLanguageCodesInOrder: requestVisibleLanguageCodes,
      sourceLanguageCode: _sourceLanguageCode,
      targetLanguageCode: _targetLanguageCode,
    );
  }

  Future<void> _writeDictionaryCache(
      int? userId, Map<String, dynamic> result) async {
    try {
      final payload = jsonEncode({
        'lang_learning': _targetLanguageCode,
        'lang_native': _sourceLanguageCode,
        'items': result['items'],
        'page': result['page'],
        'total': result['total'],
        'has_next': result['has_next'],
        if (result['total_concepts_without_topic'] != null)
          'total_concepts_without_topic':
              result['total_concepts_without_topic'],
      });
      await ApiResponseCache.instance
          .set(_dictionaryCacheName, userId, payload);
    } catch (error, stackTrace) {
      debugPrint('Failed to write dictionary cache: $error\n$stackTrace');
    }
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
        alphabeticalSortLanguage: _alphabeticalSortLanguageForRequest(),
        search: _searchController.searchQuery.trim().isNotEmpty
            ? _searchController.searchQuery.trim()
            : null,
        visibleLanguageCodes: requestVisibleLanguageCodes,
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
          .map((json) =>
              PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();

      _stateController.addItems(newItems);
      _stateController.applySorting(
        requestVisibleLanguageCodes,
        sourceLanguageCode: _sourceLanguageCode,
        targetLanguageCode: _targetLanguageCode,
      );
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
      _stateController
          .setErrorMessage('Error loading more dictionary: ${e.toString()}');
    }
    notifyListeners();
  }

  /// Loads how many of the user's cards have no topic (for filter sheet).
  Future<void> refreshTotalConceptsWithoutTopic() async {
    final user = _authProvider.currentUser;
    final visible = requestVisibleLanguageCodes;
    if (user == null || visible.isEmpty) {
      _filterController.setTotalConceptsWithoutTopic(null);
      return;
    }
    try {
      final result = await _dictionaryService.getDictionary(
        userId: user.id,
        page: 1,
        pageSize: 1,
        visibleLanguageCodes: visible,
      );
      _filterController.setTotalConceptsWithoutTopic(
        result['total_concepts_without_topic'] as int?,
      );
      notifyListeners();
    } catch (_) {
      // Keep previous count on failure.
    }
  }

  Future<bool> deleteItem(
    PairedDictionaryItem item, {
    CardProcessingStore? processingStore,
  }) async {
    try {
      final conceptId = item.conceptId;
      final userId = _authProvider.currentUser?.id;
      await _dictionaryService.deleteConcept(conceptId: conceptId);
      _optimisticRowsToRestore.removeWhere((r) => r.conceptId == conceptId);
      _stateController.removeItemByConceptId(conceptId);
      await DictionaryLocalConceptSync.onConceptDeleted(
        conceptId: conceptId,
        userId: userId,
        processingStore: processingStore,
      );
      FilterSheetTopicCountsRefresh.request(userId: item.userId);
      await _loadConceptCountTotal();
      await _loadUserAndDictionary(reset: true, isRefresh: true);
      return true;
    } catch (e) {
      _stateController
          .setErrorMessage('Error deleting translation: ${e.toString()}');
      notifyListeners();
      return false;
    }
  }

  Future<void> refresh() async {
    await _loadConceptCountTotal();
    return _loadUserAndDictionary(reset: true, isRefresh: true);
  }

  /// Language-switch load: prefer pair-scoped disk cache so Cards can unfreeze
  /// immediately; always refresh from the network in the background when cached.
  ///
  /// Returns `true` when the list was hydrated from cache (critical path done).
  /// Returns `false` when there was no cache and the network dictionary page
  /// was awaited (concept-count stays off the critical path).
  Future<bool> loadForLanguageSwitch() async {
    _updateUserDependentState();
    final userId = _authProvider.currentUser?.id;
    final hydrated = await _hydrateFromDictionaryCache(userId);
    if (hydrated) {
      notifyListeners();
      unawaited(_reloadDictionaryInBackgroundAfterLanguageSwitch());
      return true;
    }
    unawaited(_loadConceptCountTotal());
    await _loadUserAndDictionary(reset: true, isRefresh: true);
    return false;
  }

  Future<void> _reloadDictionaryInBackgroundAfterLanguageSwitch() async {
    final expectedLearning = (_targetLanguageCode ?? '').trim().toLowerCase();
    final expectedNative = (_sourceLanguageCode ?? '').trim().toLowerCase();
    final userId = _authProvider.currentUser?.id;
    try {
      final result = await _dictionaryService.getDictionary(
        userId: userId,
        page: 1,
        pageSize: DictionaryStateController.pageSize,
        sortBy: _stateController.getSortByParameter(),
        alphabeticalSortLanguage: _alphabeticalSortLanguageForRequest(),
        search: _searchController.searchQuery.trim().isNotEmpty
            ? _searchController.searchQuery.trim()
            : null,
        visibleLanguageCodes: requestVisibleLanguageCodes,
        topicIds: _filterController.getEffectiveTopicIds(),
        includeWithoutTopic: _filterController.showLemmasWithoutTopic,
        hasImages: _filterController.getEffectiveHasImages(),
        hasAudio: _filterController.getEffectiveHasAudio(),
        isComplete: _filterController.getEffectiveIsComplete(),
        leitnerBins: _filterController.getEffectiveLeitnerBinsForUser(),
        learningStatus: _filterController.getEffectiveLearningStatus(),
      );
      final learningNow = (_targetLanguageCode ?? '').trim().toLowerCase();
      final nativeNow = (_sourceLanguageCode ?? '').trim().toLowerCase();
      if (learningNow != expectedLearning || nativeNow != expectedNative) {
        return;
      }
      _applyDictionaryPayload(result);
      await _writeDictionaryCache(userId, result);
      unawaited(_loadConceptCountTotal());
      notifyListeners();
    } catch (error, stackTrace) {
      debugPrint(
        'Background dictionary reload after language switch failed: '
        '$error\n$stackTrace',
      );
    }
  }

  /// Refreshes a single concept item in-place so only that card updates.
  /// Returns false when the concept could not be loaded (placeholder stays visible).
  void insertConceptChromeAtTop(DictionaryConceptChrome chrome) {
    _stateController.prependItem(chrome.toPairedItem());
    notifyListeners();
  }

  Future<bool> refreshConceptItem(
    int conceptId, {
    DictionaryConceptChrome? stableChrome,
  }) async {
    try {
      PairedDictionaryItem? existingItem;
      for (final item in _stateController.pairedItems) {
        if (item.conceptId == conceptId) {
          existingItem = item;
          break;
        }
      }
      final stableBase = stableChrome?.toPairedItem();
      final result = await _dictionaryService.getConceptById(
        conceptId: conceptId,
        visibleLanguageCodes: requestVisibleLanguageCodes,
        userId: _authProvider.currentUser?.id,
        nativeLanguageCode:
            _authProvider.currentUser?.langNative.trim().toLowerCase(),
      );
      final itemJson = result['item'] as Map<String, dynamic>?;
      if (itemJson == null) {
        return false;
      }
      if ((itemJson['user_id'] as int?) == null &&
          existingItem?.userId != null) {
        itemJson['user_id'] = existingItem!.userId;
      }
      final incomingTopics = itemJson['topics'] as List<dynamic>?;
      if (incomingTopics == null &&
          existingItem != null &&
          existingItem.topics.isNotEmpty) {
        itemJson['topics'] = existingItem.topics;
      }
      var updated = PairedDictionaryItem.fromJson(itemJson);
      if (updated.cards.isEmpty) {
        return false;
      }
      if (stableBase != null) {
        updated = stableBase
            .withLemmaPayloadFrom(updated)
            .mergeConceptMetadataFrom(updated);
      } else {
        final assetPath =
            DictionaryConceptChrome.assetPathForConcept(conceptId);
        if ((updated.imageUrl ?? updated.imagePath1 ?? '').trim().isEmpty &&
            ConceptImageCache.getMemoryImageBytes(assetPath) != null) {
          updated = PairedDictionaryItem(
            conceptId: updated.conceptId,
            userId: updated.userId,
            cards: updated.cards,
            sourceCard: updated.sourceCard,
            targetCard: updated.targetCard,
            imagePath1: assetPath,
            imageUrl: assetPath,
            conceptTerm: updated.conceptTerm,
            conceptDescription: updated.conceptDescription,
            conceptAttribution: updated.conceptAttribution,
            photoCreatedAt: updated.photoCreatedAt,
            topicName: updated.topicName,
            topicId: updated.topicId,
            topicDescription: updated.topicDescription,
            topicIcon: updated.topicIcon,
            topics: updated.topics,
          );
        }
      }
      final exists =
          _stateController.pairedItems.any((e) => e.conceptId == conceptId);
      if (exists) {
        _stateController.updateLemmasForConcept(conceptId, updated);
      } else {
        _stateController.prependItem(updated);
      }
      await DictionaryLocalConceptSync.onConceptUpdatedFromApi(
        userId: _authProvider.currentUser?.id,
        itemJson: itemJson,
      );
      notifyListeners();
      return true;
    } catch (error, stackTrace) {
      debugPrint(
          'Failed to refresh single dictionary item: $error\n$stackTrace');
      return false;
    }
  }

  void beginInitialization() => _filterController.beginInitialization();
  void endInitialization() => _filterController.endInitialization();

  /// Clears displayed items and sets loading. Call when the dictionary tab is first
  /// shown so we never display items that were loaded in the background (e.g. from
  /// topics-changed) before the user opened the tab.
  void prepareForFirstDisplay({
    List<PairedDictionaryItem> preserveRows = const [],
  }) {
    final seen = <int>{};
    _optimisticRowsToRestore = <PairedDictionaryItem>[];
    for (final row in preserveRows) {
      if (seen.add(row.conceptId)) {
        _optimisticRowsToRestore.add(row);
      }
    }
    for (final item in _stateController.pairedItems) {
      if (item.cards.isEmpty && seen.add(item.conceptId)) {
        _optimisticRowsToRestore.add(item);
      }
    }
    _stateController.clearItems();
    _stateController.setLoading(true);
    _stateController.setErrorMessage(null);
    notifyListeners();
  }

  void initialize({void Function()? onFirstLoadComplete}) {
    _stateController.setSortOption(SortOption.random);
    _loadUserAndDictionary(onComplete: onFirstLoadComplete);
  }

  Future<void> _loadConceptCountTotal() async {
    try {
      final count = await _dictionaryService.getConceptCountTotal(
          userId: _authProvider.currentUser?.id);
      _filterController.setTotalConceptCount(count);
    } catch (error, stackTrace) {
      debugPrint(
        'Error loading total concept count: $error\n$stackTrace',
      );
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
        alphabeticalSortLanguage: _alphabeticalSortLanguageForRequest(),
        search: _searchController.searchQuery.trim(),
        visibleLanguageCodes: requestVisibleLanguageCodes,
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
          .map((json) =>
              PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();

      _stateController.setItems(items);
      _stateController.applySorting(
        requestVisibleLanguageCodes,
        sourceLanguageCode: _sourceLanguageCode,
        targetLanguageCode: _targetLanguageCode,
      );
      _stateController.setPagination(
        result['page'] as int,
        result['total'] as int,
        result['has_next'] as bool,
      );
      _stateController.setErrorMessage(null);
    } catch (e) {
      _stateController
          .setErrorMessage('Error searching dictionary: ${e.toString()}');
    }
    notifyListeners();
  }
}
