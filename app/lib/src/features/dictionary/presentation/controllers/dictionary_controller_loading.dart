part of 'dictionary_controller.dart';

/// The dictionary request, payload decoding, the cold-start cache and the
/// first-page load.
extension DictionaryControllerLoading on DictionaryController {
  /// One page for the current user, sort, search and filters. The request that
  /// starts a list ([startsList]) also asks for the exact total.
  Future<Map<String, dynamic>> _fetchDictionaryPage(
    int page, {
    int? pageSize,
    bool startsList = true,
  }) async {
    final search = _searchController.searchQuery.trim();
    // A random list is reshuffled when it loads again from its start; its next pages keep the
    // shuffle, so they neither repeat nor skip cards.
    if (startsList) _randomSeed = Random().nextInt(1 << 30);
    try {
      final result = await _dictionaryService.getDictionary(
        userId: _authProvider.currentUser?.id,
        page: page,
        pageSize: pageSize ?? DictionaryStateController.pageSize,
        sortBy: _stateController.getSortByParameter(),
        randomSeed: _randomSeed,
        search: search.isEmpty ? null : search,
        visibleLanguageCodes: requestVisibleLanguageCodes,
        topicIds: _filterController.topicIdsForApi(),
        availableTopicIds: _filterController.availableTopicIdsForApi(),
        includeWithoutTopic: _filterController.showLemmasWithoutTopic,
        hasImages: _filterController.getEffectiveHasImages(),
        hasAudio: _filterController.getEffectiveHasAudio(),
        isComplete: _filterController.getEffectiveIsComplete(),
        leitnerBins: _filterController.getEffectiveLeitnerBinsForUser(),
        cardKinds: _filterController.getEffectiveCardKinds(),
        wordTypes: _filterController.getEffectiveWordTypes(),
        includeTotalCount: startsList,
      );
      _listFailedOffline = false;
      return result;
    } catch (_) {
      _listFailedOffline = !_isOnline();
      rethrow;
    }
  }

  /// What [_fetchDictionaryPage] asks besides the page: the cold-start cache
  /// holds the first page of this request only, so a page loaded with other
  /// decks or filters (all decks: 9140 cards) never stands in for the current
  /// ones (A1.1: 100 cards).
  String _listRequestKey() {
    Object? norm(Object? v) => v is Iterable
        ? (v.map((e) => '$e').toList()..sort())
        : v?.toString();
    return jsonEncode([
      _authProvider.currentUser?.id,
      _stateController.getSortByParameter(),
      _searchController.searchQuery.trim(),
      norm(requestVisibleLanguageCodes),
      norm(_filterController.topicIdsForApi()),
      norm(_filterController.availableTopicIdsForApi()),
      _filterController.showLemmasWithoutTopic,
      norm(_filterController.getEffectiveHasImages()),
      norm(_filterController.getEffectiveHasAudio()),
      norm(_filterController.getEffectiveIsComplete()),
      norm(_filterController.getEffectiveLeitnerBinsForUser()),
      norm(_filterController.getEffectiveCardKinds()),
      norm(_filterController.getEffectiveWordTypes()),
    ]);
  }

  List<PairedDictionaryItem> _itemsOf(Map<String, dynamic> payload) =>
      (payload['items'] as List<dynamic>? ?? const <dynamic>[])
          .map((json) =>
              PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();

  /// Ends the newest first-page load: shows [payload] (network or cache) or
  /// [error], and stops any list spinner.
  void _finishFirstPageLoad({
    Map<String, dynamic>? payload,
    String? error,
    bool fromCache = false,
  }) {
    _keptItems = null;
    if (payload != null) {
      _isShowingCachedPage = fromCache;
      final items = _itemsOf(payload);
      _loadedThrough = DictionaryStateController.pageSize;
      _stateController.setItems(items);
      _stateController.setPagination(
        payload['page'] as int? ?? 1,
        payload['total'] as int? ?? items.length,
        payload['has_next'] as bool? ?? false,
      );
      _filterController.setTotalConceptsWithoutTopic(
          payload['total_concepts_without_topic'] as int?);
    }
    _stateController.setLoading(false);
    _stateController.setRefreshing(false);
    _stateController.setErrorMessage(error);
  }

  /// The cached page stays: the server has the same, or cannot be reached.
  void _settleCachedPage() {
    if (!_isShowingCachedPage) return;
    _isShowingCachedPage = false;
    _notifyChanged();
  }

  /// The cached first page of the current language pair, or null.
  Future<Map<String, dynamic>?> _cachedDictionaryPage(int? userId) async {
    // A random list is shuffled anew each time: a kept page would show, then jump.
    if (_stateController.sortOption == SortOption.random) return null;
    final cachedPayload =
        await ApiResponseCache.instance.get(_dictionaryCacheName, userId);
    if (cachedPayload == null || cachedPayload.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(cachedPayload) as Map<String, dynamic>?;
      if (decoded == null || decoded.isEmpty) return null;
      final cachedLearning =
          (decoded['lang_learning'] as String?)?.trim().toLowerCase() ?? '';
      final cachedNative =
          (decoded['lang_native'] as String?)?.trim().toLowerCase() ?? '';
      final currentLearning = (_targetLanguageCode ?? '').trim().toLowerCase();
      final currentNative = (_sourceLanguageCode ?? '').trim().toLowerCase();
      // Reject legacy unscoped payloads, any pair that is not current and a
      // page asked with other filters.
      if (cachedLearning != currentLearning ||
          cachedNative != currentNative ||
          decoded['request'] != _listRequestKey()) {
        return null;
      }
      return decoded;
    } catch (_) {
      return null;
    }
  }

  /// Loads page 1. A result that arrives after a newer first-page load started
  /// is dropped; [onComplete] still runs. One [afterReconnect] that fails leaves the kept list as it
  /// is on screen.
  Future<void> _loadUserAndDictionary(
      {bool reset = false,
      bool showLoading = true,
      bool isRefresh = false,
      bool afterReconnect = false,
      void Function()? onComplete}) async {
    if (!_listFetchesEnabled) {
      onComplete?.call();
      return;
    }
    final generation = ++_listGeneration;
    final userId = _authProvider.currentUser?.id;

    if (isRefresh) {
      _stateController.setRefreshing(true);
      _stateController.resetPagination();
    } else if (showLoading) {
      _stateController.setLoading(true);
      if (reset) {
        _stateController.resetPagination();
        _stateController.clearItems();
      }
    } else if (reset) {
      _stateController.resetPagination();
    }
    _stateController.setErrorMessage(null);
    _notifyChanged();

    try {
      _updateUserDependentState();

      // Initial load (cold start): the cached page shows at once, then the
      // server's page 1 replaces it when it differs (cards followed or
      // unfollowed, added or deleted elsewhere since it was cached).
      if (!isRefresh &&
          !reset &&
          showLoading &&
          _searchController.searchQuery.trim().isEmpty) {
        final cached = await _cachedDictionaryPage(userId);
        if (generation != _listGeneration) {
          onComplete?.call();
          return;
        }
        if (cached != null) {
          _finishFirstPageLoad(payload: cached, fromCache: true);
          onComplete?.call();
          _notifyChanged();
          unawaited(_revalidateCachedFirstPage(generation, userId, cached));
          return;
        }
      }

      final request = _listRequestKey();
      final result = await _fetchDictionaryPage(1);
      if (generation != _listGeneration) {
        onComplete?.call();
        return;
      }
      _finishFirstPageLoad(payload: result);
      await _writeDictionaryCache(userId, result, request);
      unawaited(keepWholeList());
    } catch (e) {
      final keptShown = afterReconnect && showsKeptList && generation == _listGeneration
          ? _settleKeptList(generation)
          : e is NetworkException && await _showKeptList(generation);
      if (!keptShown && generation == _listGeneration) {
        _finishFirstPageLoad(
            error: 'Error loading dictionary: ${e.toString()}');
      }
    }
    onComplete?.call();
    _notifyChanged();
  }

  /// Fetches page 1 behind a cached cold-start page and shows it when its
  /// total or cards differ; a newer load or a scrolled-on list keeps its own.
  Future<void> _revalidateCachedFirstPage(
    int generation,
    int? userId,
    Map<String, dynamic> cached,
  ) async {
    try {
      final request = _listRequestKey();
      final result = await _fetchDictionaryPage(1);
      if (generation != _listGeneration) return;
      await _writeDictionaryCache(userId, result, request);
      unawaited(keepWholeList());
      if (generation != _listGeneration) return;
      if (_stateController.currentPage > 1 || !firstPageDiffers(cached, result)) {
        _settleCachedPage();
        return;
      }
      _finishFirstPageLoad(payload: result);
      _notifyChanged();
    } catch (error, stackTrace) {
      debugPrint('Cards cold-start revalidation failed: $error\n$stackTrace');
      if (error is NetworkException && await _showKeptList(generation)) return;
      if (generation == _listGeneration) _settleCachedPage();
    }
  }

  /// Cold-start cache of the unsearched first page; search results are not it.
  Future<void> _writeDictionaryCache(
      int? userId, Map<String, dynamic> result, String request) async {
    if (_searchController.searchQuery.trim().isNotEmpty) return;
    try {
      final payload = jsonEncode({
        'lang_learning': _targetLanguageCode,
        'lang_native': _sourceLanguageCode,
        'request': request,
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
}
