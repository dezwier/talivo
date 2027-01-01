part of 'learn_screen.dart';

extension _LearnScreenStateLeitner on LearnScreenState {
  /// Loads the bins for the current filters; a call while a load runs gets
  /// one more load after it ([LatestLoadRunner]), so the last filters win.
  Future<void> _loadLeitnerDistribution() async {
    await _leitnerLoads.request();
    if (mounted) {
      _scheduleDueCountRefresh(_leitnerDistribution);
    }
  }

  Future<void> _loadLeitnerDistributionBody() async {
    if (!mounted) return;
    final user = _controller.currentUser;
    final learningLanguage = _controller.learningLanguage;

    if (user == null || learningLanguage == null || learningLanguage.isEmpty) {
      if (mounted) {
        _mutateState(() {
          _leitnerDistribution = null;
          _isLoadingLeitner = false;
        });
        _maybeSignalInitialPageReady();
      }
      return;
    }

    final userId = user.id;
    final name = 'leitner_${_controller.kind.name}_${user.langNative}_$learningLanguage';
    final old = _leitnerDistribution;
    if (old == null) {
      // The kept bins at once, whatever the request does; it replaces them when it answers.
      if (!_usesKept) _mutateState(() => _isLoadingLeitner = true);
      final kept = await _keptLeitner(name, userId);
      if (kept != null || (_usesKept && _filtersSettled)) {
        _showLeitner(kept, userId: userId, isFresh: false);
      }
    }

    // The load once the filters are in goes on from here.
    if (!_filtersSettled) {
      _leitnerWaitsForFilters = true;
      return;
    }

    final loaded = _controller.filtersReady ? await _requestLeitner(userId, learningLanguage, name) : null;
    _showLeitner(
      loaded ?? await _keptLeitner(name, userId) ?? old,
      userId: userId,
      isFresh: loaded != null,
    );
  }

  /// Puts [distribution] on the hub, unless the user it is for left meanwhile.
  void _showLeitner(LeitnerDistribution? distribution, {required int userId, required bool isFresh}) {
    if (!mounted) return;
    final isCurrent = _controller.currentUser?.id == userId;
    _mutateState(() {
      _leitnerDistribution = isCurrent ? distribution : null;
      _leitnerIsKept = isCurrent && !isFresh;
      _isLoadingLeitner = false;
    });
    _maybeSignalInitialPageReady();
  }

  /// The bins last loaded for this kind and language pair.
  Future<LeitnerDistribution?> _keptLeitner(String name, int userId) async {
    final raw = await ApiResponseCache.instance.get(name, userId);
    if (raw == null) return null;
    try {
      return LeitnerDistribution.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// The bins for the filters in use, kept under [name] (not those of a search); null when they
  /// cannot be loaded.
  Future<LeitnerDistribution?> _requestLeitner(int userId, String learningLanguage, String name) async {
    try {
      final search = _controller.searchQuery.trim();
      // Convert LearnController filters to StatisticsService format.
      // Pass bin and learning-status filters so chart and counts reflect current filter.
      final visibleTopicIds = FilterSheetTopicOrder.visibleFilterTopicIds(
        _topics,
        userId: userId,
      );
      final result = await StatisticsService.getLeitnerDistribution(
        userId: userId,
        languageCode: learningLanguage,
        topicIds: ConceptFilterSheetPrefs.topicIdsForApi(
          selectedTopicIds: _controller.selectedTopicIds,
          allAvailableTopicIds: visibleTopicIds,
          includeWithoutTopic: _controller.showLemmasWithoutTopic,
        ),
        availableTopicIds: ConceptFilterSheetPrefs.availableTopicIdsForApi(
          selectedTopicIds: _controller.selectedTopicIds,
          allAvailableTopicIds: visibleTopicIds,
        ),
        includeWithoutTopic: _controller.showLemmasWithoutTopic,
        hasImages: _controller.getEffectiveHasImages(),
        hasAudio: _controller.getEffectiveHasAudio(),
        isComplete: _controller.getEffectiveIsComplete(),
        search: search.isEmpty ? null : search,
        leitnerBins: _controller.getEffectiveLeitnerBinsForUser(),
        cardKinds: _controller.getEffectiveCardKinds(),
        wordTypes: _controller.getEffectiveWordTypes(),
        learningScriptCodes: _controller.getEffectiveLearningScriptCodes(),
      );
      if (result['success'] != true) return null;
      final loaded = (result['data'] as LeitnerDistribution).withAllBins();
      // Not after a sign-out, which emptied this user's cache.
      if (search.isEmpty && mounted && _controller.currentUser?.id == userId) {
        await ApiResponseCache.instance.set(name, userId, loaded.toJson());
      }
      return loaded;
    } catch (_) {
      return null;
    }
  }
}
