part of 'dictionary_controller.dart';

/// Payload decoding, cache hydration and the initial dictionary load.
extension DictionaryControllerLoading on DictionaryController {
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
    if (!_listFetchesEnabled) {
      onComplete?.call();
      return;
    }
    final userId = _authProvider.currentUser?.id;

    if (isRefresh) {
      _stateController.setRefreshing(true);
      _stateController.setErrorMessage(null);
      _stateController.resetPagination();
      _notifyChanged();
    } else if (reset) {
      if (showLoading) {
        _stateController.setLoading(true);
      }
      _stateController.setErrorMessage(null);
      _stateController.resetPagination();
      if (showLoading) {
        _stateController.clearItems();
      }
      _notifyChanged();
    } else {
      // Initial load (cold start): show loading; cached content may replace it.
      if (showLoading) {
        _stateController.setLoading(true);
      }
      _stateController.setErrorMessage(null);
      _notifyChanged();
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
          _notifyChanged();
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
        includeTotalCount: true,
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
}
