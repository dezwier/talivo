part of 'learn_screen.dart';

extension _LearnScreenStateLeitner on LearnScreenState {
  Future<void> _loadLeitnerDistribution({bool force = false}) async {
    while (true) {
      final existing = _leitnerInFlight;
      if (existing == null) break;
      await existing;
      if (!force || !mounted) return;
      // Another caller started a load while we waited.
      if (_leitnerInFlight != null) continue;
      break;
    }
    final task = _loadLeitnerDistributionBody();
    _leitnerInFlight = task;
    try {
      await task;
    } finally {
      if (identical(_leitnerInFlight, task)) {
        _leitnerInFlight = null;
      }
      if (mounted) {
        _scheduleDueCountRefresh(_leitnerDistribution);
      }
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
          final distribution = result['data'] as LeitnerDistribution;
          final graduationBin = distribution.graduationBin;
          final maxBinFromData = distribution.distribution.isEmpty
              ? graduationBin
              : distribution.distribution
                  .map((d) => d.bin)
                  .reduce((a, b) => a > b ? a : b);
          final maxBin =
              maxBinFromData < graduationBin ? graduationBin : maxBinFromData;
          final binDataMap = <int, LeitnerBinData>{};
          for (final binData in distribution.distribution) {
            binDataMap[binData.bin] = binData;
          }
          final completeDistribution = <LeitnerBinData>[];
          for (int bin = 0; bin <= maxBin; bin++) {
            if (binDataMap.containsKey(bin)) {
              completeDistribution.add(binDataMap[bin]!);
            } else {
              completeDistribution.add(
                LeitnerBinData(
                  bin: bin,
                  count: 0,
                  countDue: 0,
                  countNotDue: 0,
                ),
              );
            }
          }
          final completeLeitnerDistribution = LeitnerDistribution(
            languageCode: distribution.languageCode,
            distribution: completeDistribution,
            newConceptsCount: distribution.newConceptsCount,
            firstNextReviewAt: distribution.firstNextReviewAt,
            graduationBin: distribution.graduationBin,
            reviewIntervalsHours: distribution.reviewIntervalsHours,
            reviewIntervalBin8PlusHours:
                distribution.reviewIntervalBin8PlusHours,
          );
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
          final distribution = result['data'] as LeitnerDistribution;
          final graduationBin = distribution.graduationBin;
          final maxBinFromData = distribution.distribution.isEmpty
              ? graduationBin
              : distribution.distribution
                  .map((d) => d.bin)
                  .reduce((a, b) => a > b ? a : b);
          final maxBin =
              maxBinFromData < graduationBin ? graduationBin : maxBinFromData;
          final binDataMap = <int, LeitnerBinData>{};
          for (final binData in distribution.distribution) {
            binDataMap[binData.bin] = binData;
          }
          final completeDistribution = <LeitnerBinData>[];
          for (int bin = 0; bin <= maxBin; bin++) {
            if (binDataMap.containsKey(bin)) {
              completeDistribution.add(binDataMap[bin]!);
            } else {
              completeDistribution.add(
                LeitnerBinData(bin: bin, count: 0, countDue: 0, countNotDue: 0),
              );
            }
          }
          _pendingLeitnerDistribution = LeitnerDistribution(
            languageCode: distribution.languageCode,
            distribution: completeDistribution,
            newConceptsCount: distribution.newConceptsCount,
            firstNextReviewAt: distribution.firstNextReviewAt,
            graduationBin: distribution.graduationBin,
            reviewIntervalsHours: distribution.reviewIntervalsHours,
            reviewIntervalBin8PlusHours:
                distribution.reviewIntervalBin8PlusHours,
          );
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
