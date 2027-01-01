import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_local_concept_sync.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/data/words_first_open_store.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/dictionary/domain/cards_search.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_first_page.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_filter_controller.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_search_controller.dart';

part 'dictionary_controller_loading.dart';
part 'dictionary_controller_whole_list.dart';

/// Main dictionary controller that coordinates between focused sub-controllers.
/// Maintains backward compatibility with existing DictionaryScreen.
class DictionaryController extends ChangeNotifier implements FilterState {
  final AuthProvider _authProvider;

  /// The cards listed: those of Words or those of Phrases.
  final CardKind kind;
  late final DictionaryStateController _stateController;
  late final DictionaryFilterController _filterController;
  final DictionarySearchController _searchController;
  final DictionaryService _dictionaryService;

  String? _sourceLanguageCode;
  String? _targetLanguageCode;
  (int, int)? _previousUserKey;
  bool _listFetchesEnabled = false;

  /// Bumped by every first-page load and by an account change; a response
  /// whose load is no longer the newest is dropped, so the newest one wins.
  int _listGeneration = 0;

  /// The list is a cached first page the server has not answered for yet.
  bool _isShowingCachedPage = false;
  bool get isShowingCachedPage => _isShowingCachedPage;

  /// The random sort's shuffle for the list loaded now ([_fetchDictionaryPage]).
  int _randomSeed = 0;

  /// How far into the server's list the loaded pages reach: where the next request starts.
  int _loadedThrough = 0;

  /// After a failed next-page fetch, none starts before this: scrolling asks on every event.
  DateTime? _loadMoreRetryAt;

  /// Set on an account change: page 1 of the new user loads once no
  /// initialization is running (the screen applies their topics and filters).
  bool _reloadAfterInitialization = false;

  /// The fetch of the whole list that runs ([keepWholeList]); null: none, or one that no longer counts.
  Object? _wholeListRun;

  /// Runs [keepWholeList] once the learner's cards have not changed for [_wholeListDelay].
  Timer? _wholeListTimer;
  final Duration _wholeListDelay;

  /// All cards of the kept whole list while the list on screen comes from it ([_showKeptList]), and
  /// the load that ended with it.
  List<PairedDictionaryItem>? _keptItems;
  int _keptGeneration = 0;

  /// Whether the phone has a connection.
  final bool Function() _isOnline;

  /// The newest request for the list failed while the phone had no connection.
  bool _listFailedOffline = false;

  DictionaryController(
    this._authProvider, {
    required this.kind,
    bool Function()? isOnline,
    @visibleForTesting Duration wholeListDelay = const Duration(minutes: 2),
  })  : _isOnline = isOnline ?? (() => true),
        _wholeListDelay = wholeListDelay,
        _searchController = DictionarySearchController(),
        _dictionaryService = DictionaryService.instance {
    _stateController = DictionaryStateController();

    _filterController = DictionaryFilterController(_authProvider, kind: kind);

    _filterController.onFiltersChanged =
        () => _reloadUnlessKept(showLoading: false);

    _stateController.addListener(notifyListeners);
    _filterController.addListener(notifyListeners);
    _searchController.addListener(notifyListeners);

    // Initialize
    _previousUserKey = _authProvider.userDataKey;
    _authProvider.addListener(_onAuthChanged);
    CardsListStore.changes.addListener(_onCardsChanged);
    _updateUserDependentState();
  }

  /// Cards tab is visible; list fetches may hit the network.
  void enableListFetches() {
    _listFetchesEnabled = true;
  }

  void _onCardsChanged() {
    _wholeListTimer?.cancel();
    _wholeListTimer = Timer(_wholeListDelay, keepWholeList);
  }

  void _onAuthChanged() {
    final previousUserKey = _previousUserKey;
    final currentUserKey = _authProvider.userDataKey;
    final previousNative = _sourceLanguageCode;
    final previousLearning = _targetLanguageCode;

    _updateUserDependentState();

    if (previousUserKey == null && currentUserKey != null) {
      beginInitialization();
      resetFiltersToDefault();
      endInitialization();
    }
    _previousUserKey = currentUserKey;

    final userChanged = previousUserKey != currentUserKey;
    if (userChanged) {
      // Nothing of the previous account (or deleted data) may stay or land late.
      _listGeneration++;
      _wholeListRun = null;
      _keptItems = null;
      _stateController.clearItems();
      _stateController.setPagination(1, 0, false);
      _reloadAfterInitialization =
          currentUserKey != null && _listFetchesEnabled;
      if (_reloadAfterInitialization) scheduleMicrotask(_reloadForNewUser);
    }
    final languageOnlyChange = !userChanged &&
        currentUserKey != null &&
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
    if (user?.langNative != _sourceLanguageCode || user?.langLearning != _targetLanguageCode) {
      // Another pair: what a running fetch of the whole list still gets is of two pairs.
      _wholeListRun = null;
      _keptItems = null;
    }
    if (user != null) {
      _sourceLanguageCode = user.langNative;
      _targetLanguageCode = user.langLearning;
    } else {
      _sourceLanguageCode = 'en';
      _targetLanguageCode = null;
    }
  }

  /// Lets the `part` extension notify listeners without reaching for the
  /// protected member directly.
  void _notifyChanged() => notifyListeners();

  @override
  void dispose() {
    _listGeneration++; // what a running load still gets is dropped
    _reloadAfterInitialization = false;
    _wholeListRun = null;
    _wholeListTimer?.cancel();
    CardsListStore.changes.removeListener(_onCardsChanged);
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
    if (learning.isEmpty && native.isEmpty) return 'dictionary${kind.storageSuffix}';
    return 'dictionary_${native}_$learning${kind.storageSuffix}';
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
  Set<String> get selectedWordTypes => _filterController.selectedWordTypes;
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
      _reloadUnlessKept(showLoading: false);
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
    bool singleTopic = false,
  }) =>
      _filterController.absorbNewlyIntroducedTopicIds(
        allTopicIds,
        previouslyAvailable: previouslyAvailable,
        singleTopic: singleTopic,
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
    Set<String>? wordTypes,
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
        wordTypes: wordTypes,
        learningScriptCodes: learningScriptCodes,
      );

  void resetFiltersToDefault() => _filterController.resetFiltersToDefault();

  void setSortOption(SortOption option) {
    if (_restsOnKeptList) return;
    _stateController.setSortOption(option);
    _loadUserAndDictionary(reset: true);
  }

  void setSearchQuery(String query) {
    _searchController.setSearchQuery(query, onSearch: () {
      if (_restsOnKeptList) {
        _showKeptItems();
      } else if (query.trim().isEmpty) {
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
  List<int>? getTopicIdsForApi() => _filterController.topicIdsForApi();
  List<int>? getAvailableTopicIdsForApi() =>
      _filterController.availableTopicIdsForApi();
  String? getEffectiveLeitnerBinsForUser() =>
      _filterController.getEffectiveLeitnerBinsForUser();
  int? getEffectiveHasImages() => _filterController.getEffectiveHasImages();
  int? getEffectiveHasAudio() => _filterController.getEffectiveHasAudio();
  int? getEffectiveIsComplete() => _filterController.getEffectiveIsComplete();
  String getEffectiveCardKinds() => _filterController.getEffectiveCardKinds();
  String? getEffectiveWordTypes() => _filterController.getEffectiveWordTypes();
  List<String>? getEffectiveLearningScriptCodes() =>
      _filterController.getEffectiveLearningScriptCodes();

  // ============================================================================
  // Dictionary loading methods
  // ============================================================================

  /// Appends the next page. A page that arrives after a newer first-page load
  /// started is dropped. Without a connection the kept cards follow instead; any other failure is
  /// only logged (the loaded list stays) and the page asked for again later.
  Future<void> loadMoreDictionary() async {
    if (_stateController.isLoadingMore || !_stateController.hasNextPage) {
      return;
    }
    final retryAt = _loadMoreRetryAt;
    if (retryAt != null && DateTime.now().isBefore(retryAt)) return;
    _loadMoreRetryAt = null;
    final generation = _listGeneration;
    // Silent: the list's footer already shows that more is coming.
    _stateController.setLoadingMore(true, notify: false);

    try {
      // Later pages are larger than the first, so they are counted in their own size from
      // the list's start: the first of them repeats the first page's cards, which
      // [DictionaryStateController.addItems] skips.
      const size = DictionaryStateController.morePageSize;
      final page = _loadedThrough ~/ size + 1;
      final result =
          await _fetchDictionaryPage(page, pageSize: size, startsList: false);
      if (generation != _listGeneration) return;
      _loadedThrough = page * size;
      _stateController.addItems(_itemsOf(result));
      // Keep the first-page exact COUNT; later pages return a watermark total.
      final existingTotal = _stateController.totalItems;
      final pageTotal = result['total'] as int? ?? 0;
      _stateController.setPagination(
        _stateController.currentPage + 1,
        existingTotal > pageTotal ? existingTotal : pageTotal,
        result['has_next'] as bool,
      );
    } catch (error, stackTrace) {
      debugPrint('Error loading more dictionary: $error\n$stackTrace');
      _loadMoreRetryAt = DateTime.now().add(const Duration(seconds: 2));
      if (error is NetworkException && !_isOnline()) await _showKeptList(generation, continues: true);
    } finally {
      _stateController.setLoadingMore(false);
      notifyListeners();
    }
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
      final count = await _dictionaryService.getFacetCounts(
        userId: user.id,
        visibleLanguageCodes: visible,
        cardKinds: getEffectiveCardKinds(),
      );
      _filterController.setTotalConceptsWithoutTopic(count);
      notifyListeners();
    } catch (_) {
      // Keep previous count on failure.
    }
  }

  /// Deletes the concept; returns null on success, else the error to show.
  Future<String?> deleteItem(
    PairedDictionaryItem item, {
    CardProcessingStore? processingStore,
  }) async {
    try {
      final conceptId = item.conceptId;
      final userId = _authProvider.currentUser?.id;
      await _dictionaryService.deleteConcept(conceptId: conceptId);
      _keptItems = null; // the API answers, and the kept list still has the card
      _stateController.removeItemByConceptId(conceptId);
      processingStore?.forgetConcept(conceptId);
      await DictionaryLocalConceptSync.onConceptDeleted(
        conceptId: conceptId,
        userId: userId,
      );
      FilterSheetTopicCountsRefresh.request(userId: item.userId);
      // The row went locally: a reload would take the list back to page 1.
      await _loadConceptCountTotal();
      notifyListeners();
      return null;
    } catch (e) {
      return 'Error deleting translation: ${e.toString()}';
    }
  }

  Future<void> refresh() async {
    if (_restsOnKeptList) return;
    await _loadConceptCountTotal();
    return _loadUserAndDictionary(reset: true, isRefresh: true);
  }

  /// Page 1 again for the current filters. An empty list shows its loading
  /// placeholders meanwhile; cards on screen stay until the new page is in.
  void reloadFirstPage() =>
      _reloadUnlessKept(showLoading: _stateController.pairedItems.isEmpty);

  /// Language-switch load: prefer pair-scoped disk cache so Cards can unfreeze
  /// immediately; always refresh from the network in the background when cached.
  /// Without a cache the network page is awaited (concept-count stays off this
  /// critical path).
  Future<void> loadForLanguageSwitch() async {
    await _applyDefaultSort();
    final userId = _authProvider.currentUser?.id;
    final generation = ++_listGeneration;
    final cached = await _cachedDictionaryPage(userId);
    if (generation != _listGeneration) return; // a newer load owns the list
    if (cached != null) {
      _finishFirstPageLoad(payload: cached, fromCache: true);
      notifyListeners();
      unawaited(_reloadDictionaryInBackgroundAfterLanguageSwitch());
      return;
    }
    unawaited(_loadConceptCountTotal());
    await _loadUserAndDictionary(reset: true, isRefresh: true);
  }

  Future<void> _reloadDictionaryInBackgroundAfterLanguageSwitch() async {
    final generation = ++_listGeneration;
    final userId = _authProvider.currentUser?.id;
    try {
      final request = _listRequestKey();
      final result = await _fetchDictionaryPage(1);
      if (generation != _listGeneration) return;
      _finishFirstPageLoad(payload: result);
      await _writeDictionaryCache(userId, result, request);
      unawaited(_loadConceptCountTotal());
      unawaited(keepWholeList());
      notifyListeners();
    } catch (error, stackTrace) {
      debugPrint(
        'Background dictionary reload after language switch failed: '
        '$error\n$stackTrace',
      );
      if (error is NetworkException && await _showKeptList(generation)) return;
      if (generation == _listGeneration) _settleCachedPage();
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
        nativeLanguageCode:
            _authProvider.currentUser?.langNative.trim().toLowerCase(),
      );
      _keptItems = null; // the API answers, and the kept list has the card as it was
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
      // Moved to the other subject: it does not come back to this list.
      if (updated.kind != kind) {
        _stateController.removeItemByConceptId(conceptId);
        notifyListeners();
        return false;
      }
      if (updated.cards.isEmpty) {
        return false;
      }
      if (stableBase != null) {
        updated = stableBase
            .withLemmaPayloadFrom(updated)
            .mergeConceptMetadataFrom(updated);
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

  void endInitialization() {
    _filterController.endInitialization();
    if (_reloadAfterInitialization) scheduleMicrotask(_reloadForNewUser);
  }

  void _reloadForNewUser() {
    // Still initializing: its endInitialization tries again.
    if (!_reloadAfterInitialization || _filterController.isInitializing) return;
    _reloadAfterInitialization = false;
    _loadUserAndDictionary(reset: true);
  }

  /// Clears displayed items and sets loading. Call when the dictionary tab is first
  /// shown so we never display items that were loaded in the background (e.g. from
  /// topics-changed) before the user opened the tab.
  void prepareForFirstDisplay() {
    _stateController.clearItems();
    _stateController.setLoading(true);
    _stateController.setErrorMessage(null);
    notifyListeners();
  }

  void initialize({void Function()? onFirstLoadComplete}) {
    unawaited(_applyDefaultSort().then((_) => _loadUserAndDictionary(onComplete: onFirstLoadComplete)));
  }

  /// The order the cards start in for the current user and learning language: course order the
  /// first time they are opened ([WordsFirstOpenStore]), a random one any time after.
  Future<void> _applyDefaultSort() async {
    _updateUserDependentState();
    final first = await const WordsFirstOpenStore()
        .isFirstOpen(_authProvider.currentUser?.id, _targetLanguageCode, kind: kind);
    _stateController.setSortOption(first ? SortOption.packOrder : SortOption.random);
  }

  Future<void> _loadConceptCountTotal() async {
    try {
      final count = await _dictionaryService.getConceptCountTotal(
          userId: _authProvider.currentUser?.id, kind: kind);
      _filterController.setTotalConceptCount(count);
    } catch (error, stackTrace) {
      debugPrint(
        'Error loading total concept count: $error\n$stackTrace',
      );
    }
  }

  Future<void> _performSearch() async {
    final generation = ++_listGeneration;
    _stateController.setErrorMessage(null);
    notifyListeners();

    try {
      final result = await _fetchDictionaryPage(1);
      if (generation != _listGeneration) return;
      _finishFirstPageLoad(payload: result);
    } catch (e) {
      if (e is NetworkException && await _showKeptList(generation)) return;
      if (generation != _listGeneration) return;
      _finishFirstPageLoad(
          error: 'Error searching dictionary: ${e.toString()}');
    }
    notifyListeners();
  }
}
