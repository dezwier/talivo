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

    // Keeps the loading state: the load once the filters are in shows the bins.
    if (!_learnFiltersReady) {
      _leitnerWaitsForFilters = true;
      return;
    }

    // Store user ID to verify it hasn't changed during async call
    final userId = user.id;
    // Store old distribution to show while loading
    final oldDistribution = _leitnerDistribution;

    // Only show loading spinner if we don't have old content to show
    if (oldDistribution == null) {
      _mutateState(() {
        _isLoadingLeitner = true;
      });
    }

    try {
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
        search: _controller.searchQuery.trim().isNotEmpty
            ? _controller.searchQuery.trim()
            : null,
        leitnerBins: _controller.getEffectiveLeitnerBinsForUser(),
        learningStatus: _controller.getEffectiveLearningStatus(),
        cardKinds: _controller.getEffectiveCardKinds(),
        wordTypes: _controller.getEffectiveWordTypes(),
        learningScriptCodes: _controller.getEffectiveLearningScriptCodes(),
      );

      if (mounted) {
        final currentUser = _controller.currentUser;
        if (currentUser == null || currentUser.id != userId) {
          _mutateState(() {
            _leitnerDistribution = null;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
          return;
        }
        if (result['success'] == true) {
          final completeLeitnerDistribution =
              (result['data'] as LeitnerDistribution).withAllBins();
          _mutateState(() {
            _leitnerDistribution = completeLeitnerDistribution;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
        } else {
          _mutateState(() {
            if (oldDistribution == null) _leitnerDistribution = null;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
        }
      } else {
        _leitnerLoadCompletedWhileUnmounted = true;
        if (result['success'] == true) {
          _pendingLeitnerDistribution =
              (result['data'] as LeitnerDistribution).withAllBins();
        }
      }
    } catch (e) {
      if (mounted) {
        final currentUser = _controller.currentUser;
        if (currentUser == null || currentUser.id != userId) {
          _mutateState(() {
            _leitnerDistribution = null;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
        } else {
          _mutateState(() {
            if (oldDistribution == null) _leitnerDistribution = null;
            _isLoadingLeitner = false;
          });
          _maybeSignalInitialPageReady();
        }
      } else {
        _leitnerLoadCompletedWhileUnmounted = true;
      }
    }
  }
}
