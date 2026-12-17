part of 'learn_screen.dart';

extension _LearnScreenFilterSheet on LearnScreenState {
  Future<void> _showLearnFilterSheet() async {
    final learn = _controller;
    await learn.refreshTotalConceptsWithoutTopic();
    if (!mounted) return;
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final userId = learn.currentUser?.id;
    if (userId != null &&
        (topicsProvider.topics.isEmpty ||
            FilterSheetResourceCache.instance
                .shouldBackgroundRefreshTopicsForLearn(userId))) {
      unawaited(
        topicsProvider.refresh().whenComplete(
              () => FilterSheetResourceCache.instance
                  .markLearnTopicsRefreshCompleted(userId),
            ),
      );
    }

    Future<void> persistPrefs() async {
      final user = learn.currentUser;
      final lang = learn.learningLanguage;
      final topics = topicsProvider.topics;
      if (user == null || lang == null || lang.isEmpty || topics.isEmpty) {
        return;
      }
      final snapshot = ConceptFilterSheetPrefs.snapshot(
        selectedTopicIds: Set<int>.from(learn.selectedTopicIds),
        allAvailableTopicIds: topics.map((t) => t.id).toSet(),
        includeWithoutTopic: learn.showLemmasWithoutTopic,
        hasImages: learn.hasImages,
        hasNoImages: learn.hasNoImages,
        hasAudio: learn.hasAudio,
        hasNoAudio: learn.hasNoAudio,
        isComplete: learn.isComplete,
        isIncomplete: learn.isIncomplete,
        leitnerBins: learn.selectedLeitnerBins,
        learningStatus: learn.selectedLearningStatus,
        cardKinds: learn.selectedCardKinds,
        wordTypes: learn.selectedWordTypes,
        learningScriptCodes: learn.selectedLearningScriptCodes,
      );
      await _learnFilterSheetPrefsStore.save(
        userId: user.id,
        learningLanguageCode: lang,
        prefs: snapshot,
      );
    }

    Future<Map<int, int>?> loadTopicCounts(
      List<Topic> topics,
      List<String> languageCodes,
    ) async {
      final topicUserPairs = topicUserPairsForDictionaryCounts(
        topics,
        learn.currentUser?.id,
      );
      if (topicUserPairs.isEmpty) return null;
      final countsResult = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: languageCodes,
      );
      final counts = countsResult?['counts'] as Map<String, int>?;
      if (counts == null) return null;
      return Map<int, int>.fromEntries(
        counts.entries
            .map((entry) => MapEntry(int.parse(entry.key), entry.value)),
      );
    }

    final languagesToShow = <String>[];
    if (learn.nativeLanguage != null && learn.nativeLanguage!.isNotEmpty) {
      languagesToShow.add(learn.nativeLanguage!);
    }
    if (learn.learningLanguage != null &&
        learn.learningLanguage!.isNotEmpty &&
        learn.learningLanguage != learn.nativeLanguage) {
      languagesToShow.add(learn.learningLanguage!);
    }
    if (languagesToShow.isEmpty) {
      languagesToShow.add('en');
    }
    final langs = [...languagesToShow]..sort();

    final learningLang = learn.learningLanguage ?? '';
    final peekList = learningLang.isNotEmpty
        ? FilterSheetResourceCache.instance.peekLanguageScripts(learningLang)
        : null;
    final initialScriptOpts = _learningScriptOptions.isNotEmpty
        ? _learningScriptOptions
        : List<Map<String, dynamic>>.from(
            peekList ?? const <Map<String, dynamic>>[],
          );
    final allCodes = initialScriptOpts
        .map((r) => (r['script_code'] as String?)?.toLowerCase() ?? '')
        .where((c) => c.isNotEmpty)
        .toSet();
    final scriptCodes = FilterSheetPendingScriptCodes(
      learn.selectedLearningScriptCodes.isEmpty
          ? (allCodes.length > 1 ? Set<String>.from(allCodes) : <String>{})
          : Set<String>.from(learn.selectedLearningScriptCodes),
    );
    final scriptTrailing = learningLang.isEmpty
        ? null
        : LearnFilterScriptTrailing(
            learningLanguageCode: learningLang,
            scriptCodes: scriptCodes,
            initialOptionsFromParent: initialScriptOpts,
            onOptionsLoaded: (rows) {
              _mutateState(() => _learningScriptOptions = rows);
            },
          );

    if (!mounted) return;
    showHydratingFilterSheet(
      context: context,
      filterState: learn,
      onApplyFilters: ({
        Set<int>? topicIds,
        bool? showLemmasWithoutTopic,
        Set<String>? learningStatus,
        Set<String>? cardKinds,
        Set<String>? wordTypes,
      }) async {
        final nextTopicIds = topicIds ?? learn.selectedTopicIds;
        final nextShowWithoutTopic =
            showLemmasWithoutTopic ?? learn.showLemmasWithoutTopic;
        final nextLearningStatus =
            learningStatus ?? learn.selectedLearningStatus;
        final nextCardKinds = cardKinds ?? learn.selectedCardKinds;
        final nextWordTypes = wordTypes ?? learn.selectedWordTypes;
        final scriptsForState = learningLang.isEmpty || allCodes.length <= 1
            ? <String>{}
            : Set<String>.from(scriptCodes.codes);
        final scriptChanged = learningLang.isNotEmpty &&
            allCodes.length > 1 &&
            !setEquals(scriptsForState, learn.selectedLearningScriptCodes);
        final hasChanges = !setEquals(nextTopicIds, learn.selectedTopicIds) ||
            nextShowWithoutTopic != learn.showLemmasWithoutTopic ||
            !setEquals(nextLearningStatus, learn.selectedLearningStatus) ||
            !setEquals(nextCardKinds, learn.selectedCardKinds) ||
            !setEquals(nextWordTypes, learn.selectedWordTypes) ||
            scriptChanged;
        if (!hasChanges) return;
        learn.batchUpdateFilters(
          topicIds: topicIds,
          showLemmasWithoutTopic: showLemmasWithoutTopic,
          learningStatus: learningStatus,
          cardKinds: cardKinds,
          wordTypes: wordTypes,
          learningScriptCodes: learningLang.isEmpty ? null : scriptsForState,
        );
        await _afterShellSharedFilterApplyLearn();
        await persistPrefs();
      },
      topics: topicsProvider.topics,
      userId: learn.currentUser?.id,
      topicCountsLanguageCodes: langs,
      listenToTopicsProvider: topicsProvider,
      searchQuery: learn.searchQuery,
      onSearchQueryChanged: _handleSearchQueryChanged,
      appliedCountFiltered: learn.filteredConceptsCount,
      appliedCountTotal: learn.accessibleCardCount,
      fetchCountPreview: (PendingFilterSnapshot pending) async {
        try {
          final user = learn.currentUser;
          final lang = learn.learningLanguage;
          if (user == null || lang == null || lang.isEmpty) return null;

          const previewMaxN = 1;
          final visibleTopicIds = FilterSheetTopicOrder.visibleFilterTopicIds(
            topicsProvider.topics,
            userId: user.id,
          );
          final topicList = ConceptFilterSheetPrefs.topicIdsForApi(
            selectedTopicIds: pending.topicIds,
            allAvailableTopicIds: visibleTopicIds,
            includeWithoutTopic: pending.showLemmasWithoutTopic,
          );
          final availableTopicIds =
              ConceptFilterSheetPrefs.availableTopicIdsForApi(
            selectedTopicIds: pending.topicIds,
            allAvailableTopicIds: visibleTopicIds,
          );
          final learningStatus = learningStatusParam(pending.learningStatus);
          final cardKinds = cardKindsParam(pending.cardKinds);
          final wordTypes = effectiveWordTypesParam(
            selectedWordTypes: pending.wordTypes,
            selectedCardKinds: pending.cardKinds,
          );
          final List<String>? learningScriptCodesForPreview;
          if (learningLang.isEmpty || allCodes.length <= 1) {
            learningScriptCodesForPreview = null;
          } else {
            final c = scriptCodes.codes;
            learningScriptCodesForPreview =
                c.isEmpty ? null : (List<String>.from(c)..sort());
          }
          // Without a choice, a lesson teaches every script of the language.
          final scripts =
              learningScriptCodesForPreview?.length ?? allCodes.length;

          final cardMode = learn.cardMode.isEmpty ? 'learned' : learn.cardMode;
          final includeNewCards = cardMode == 'new';
          final includeLearnedCards =
              cardMode == 'learned' || cardMode == 'practice';
          final result = await LearnService.getNewCards(
            userId: user.id,
            language: lang,
            nativeLanguage: user.langNative,
            maxN: previewMaxN,
            search: learn.searchQuery.trim().isNotEmpty
                ? learn.searchQuery.trim()
                : null,
            topicIds: topicList,
            availableTopicIds: availableTopicIds,
            includeWithoutTopic: pending.showLemmasWithoutTopic,
            hasImages: learn.getEffectiveHasImages(),
            hasAudio: learn.getEffectiveHasAudio(),
            isComplete: learn.getEffectiveIsComplete(),
            includeWithUserLemma: includeLearnedCards,
            includeWithoutUserLemma: includeNewCards,
            leitnerBins: learn.getEffectiveLeitnerBinsForUser(),
            learningStatus: learningStatus,
            learningScriptCodes: learningScriptCodesForPreview,
            cardKinds: cardKinds,
            wordTypes: wordTypes,
            cardMode: cardMode,
          );

          if (result['success'] != true) return null;
          final filtered = result['filtered_concepts_count'] as int?;
          if (filtered == null) return null;
          final total = learn.accessibleCardCount ??
              await DictionaryService.instance.getConceptCountTotal(
                userId: user.id,
              );
          return (
            filtered: filtered,
            total: total,
            scriptCards: result['filtered_cards_count'] as int?,
            scripts: scripts,
          );
        } catch (_) {
          return null;
        }
      },
      hideHeaderCountsUntilFirstPreview: true,
      countWithoutTopic: learn.totalConceptsWithoutTopic,
      onRefreshCountWithoutTopic: () async {
        await learn.refreshTotalConceptsWithoutTopic();
        return learn.totalConceptsWithoutTopic;
      },
      trailingContent: scriptTrailing,
      topicActionsDelegate: const DefaultFilterSheetTopicActionsDelegate(),
      onOpenCardsWithoutTopic: (sheetContext, pending) {
        final user = learn.currentUser;
        if (user == null) return;
        final l10n = AppLocalizations.of(sheetContext)!;
        showDictionaryCardsDrawer(
          context: sheetContext,
          currentUser: user,
          title: l10n.filterNoTopicChip,
          totalItemsLabel: learn.totalConceptsWithoutTopic,
          dictionaryUserId: user.id,
          topicIds: const <int>[],
          includeWithoutTopic: true,
          leitnerBins: learn.getEffectiveLeitnerBinsForUser(),
          learningStatus: learningStatusParam(pending.learningStatus),
          cardKinds: cardKindsParam(pending.cardKinds),
          wordTypes: effectiveWordTypesParam(
            selectedWordTypes: pending.wordTypes,
            selectedCardKinds: pending.cardKinds,
          ),
          search: learn.searchQuery.trim().isEmpty
              ? null
              : learn.searchQuery.trim(),
          hasImages: learn.getEffectiveHasImages(),
          hasAudio: learn.getEffectiveHasAudio(),
          isComplete: learn.getEffectiveIsComplete(),
          canEditCards: true,
        );
      },
      loadTopicCounts: loadTopicCounts,
    );
  }
}
