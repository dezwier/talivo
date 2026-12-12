part of 'dictionary_controller.dart';

/// The dictionary request, payload decoding, the cold-start cache and the
/// first-page load.
extension DictionaryControllerLoading on DictionaryController {
  /// One page for the current user, sort, search and filters. The first page
  /// also asks for the exact total.
  Future<Map<String, dynamic>> _fetchDictionaryPage(int page) {
    final search = _searchController.searchQuery.trim();
    return _dictionaryService.getDictionary(
      userId: _authProvider.currentUser?.id,
      page: page,
      pageSize: DictionaryStateController.pageSize,
      sortBy: _stateController.getSortByParameter(),
      alphabeticalSortLanguage: _alphabeticalSortLanguageForRequest(),
      search: search.isEmpty ? null : search,
      visibleLanguageCodes: requestVisibleLanguageCodes,
      topicIds: _filterController.topicIdsForApi(),
      availableTopicIds: _filterController.availableTopicIdsForApi(),
      includeWithoutTopic: _filterController.showLemmasWithoutTopic,
      hasImages: _filterController.getEffectiveHasImages(),
      hasAudio: _filterController.getEffectiveHasAudio(),
      isComplete: _filterController.getEffectiveIsComplete(),
      leitnerBins: _filterController.getEffectiveLeitnerBinsForUser(),
      learningStatus: _filterController.getEffectiveLearningStatus(),
      cardKinds: _filterController.getEffectiveCardKinds(),
      wordTypes: _filterController.getEffectiveWordTypes(),
      includeTotalCount: page == 1,
    );
  }

  List<PairedDictionaryItem> _itemsOf(Map<String, dynamic> payload) =>
      (payload['items'] as List<dynamic>? ?? const <dynamic>[])
          .map((json) =>
              PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();

  /// Ends the newest first-page load: shows [payload] (network or cache) or
  /// [error], and stops any list spinner.
  void _finishFirstPageLoad({Map<String, dynamic>? payload, String? error}) {
    if (payload != null) {
      final items = _itemsOf(payload);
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
    _stateController.setLoading(false);
    _stateController.setRefreshing(false);
    _stateController.setErrorMessage(error);
  }

  /// The cached first page of the current language pair, or null.
  Future<Map<String, dynamic>?> _cachedDictionaryPage(int? userId) async {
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
      // Reject legacy unscoped payloads and any pair that is not current.
      if (cachedLearning != currentLearning || cachedNative != currentNative) {
        return null;
      }
      return decoded;
    } catch (_) {
      return null;
    }
  }

  /// Loads page 1. A result that arrives after a newer first-page load started
  /// is dropped; [onComplete] still runs.
  Future<void> _loadUserAndDictionary(
      {bool reset = false,
      bool showLoading = true,
      bool isRefresh = false,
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

      // Initial load (cold start): cached cards stay; no background replacement.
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
          _finishFirstPageLoad(payload: cached);
          onComplete?.call();
          _notifyChanged();
          return;
        }
      }

      final result = await _fetchDictionaryPage(1);
      if (generation != _listGeneration) {
        onComplete?.call();
        return;
      }
      _finishFirstPageLoad(payload: result);
      await _writeDictionaryCache(userId, result);
    } catch (e) {
      if (generation == _listGeneration) {
        _finishFirstPageLoad(
            error: 'Error loading dictionary: ${e.toString()}');
      }
    }
    onComplete?.call();
    _notifyChanged();
  }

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

  /// Cold-start cache of the unsearched first page; search results are not it.
  Future<void> _writeDictionaryCache(
      int? userId, Map<String, dynamic> result) async {
    if (_searchController.searchQuery.trim().isNotEmpty) return;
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
}
