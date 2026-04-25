import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/hydrating_filter_sheet_modal.dart';
import 'package:archipelago/src/common_widgets/pending_filter_snapshot.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/dictionary_filter_sheet_trailing_host.dart';
import 'package:archipelago/src/features/learn/data/learn_filter_sheet_prefs_store.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_filter_script_trailing.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/presentation/card_learn_filter_host.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';

/// Opens the shared Cards/Learn filter bottom sheet (shell app bar).
void showCardLearnShellFilterSheet({
  required BuildContext context,
  required CardLearnFilterHost host,
  required int shellTabIndex,
}) {
  final learn = host.learn;
  final dict = host.dictionary;
  if (learn == null || dict == null) return;
  if (shellTabIndex != 1 && shellTabIndex != 2) return;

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
    if (user == null || lang == null || lang.isEmpty || topics.isEmpty) return;
    final snapshot = LearnFilterSheetPrefs.snapshot(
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
      learningScriptCodes: learn.selectedLearningScriptCodes,
    );
    await LearnFilterSheetPrefsStore().save(
      userId: user.id,
      learningLanguageCode: lang,
      prefs: snapshot,
    );
  }

  String? learningStatusParamDict(Set<String> selected) {
    const allStatuses = {'new', 'due', 'practiced', 'graduated'};
    if (selected.isEmpty) return null;
    if (selected.length == allStatuses.length &&
        selected.containsAll(allStatuses) &&
        allStatuses.containsAll(selected)) {
      return null;
    }
    return (selected.toList()..sort()).join(',');
  }

  String? learningStatusParamLearn(Set<String> selected) {
    const allStatuses = {'new', 'due', 'practiced', 'graduated'};
    if (selected.isEmpty) return null;
    if (selected.length == allStatuses.length &&
        selected.containsAll(allStatuses) &&
        allStatuses.containsAll(selected)) {
      return null;
    }
    return (selected.toList()..sort()).join(',');
  }

  Future<({int filtered, int total})?> fetchLearnPreview(
    PendingFilterSnapshot p,
  ) async {
    final user = learn.currentUser;
    final learningLanguage = learn.learningLanguage;
    if (user == null || learningLanguage == null || learningLanguage.isEmpty) {
      return null;
    }
    final topicIds = p.topicIds.isEmpty ? null : p.topicIds.toList();
    final learningStatus = learningStatusParamLearn(p.learningStatus);
    final search = learn.searchQuery.trim().isNotEmpty
        ? learn.searchQuery.trim()
        : null;
    try {
      final cardsResult = await LearnService.getNewCards(
        userId: user.id,
        language: learningLanguage,
        nativeLanguage: user.langNative,
        maxN: 1,
        search: search,
        topicIds: topicIds,
        includeWithoutTopic: p.showLemmasWithoutTopic,
        hasImages: learn.getEffectiveHasImages(),
        hasAudio: learn.getEffectiveHasAudio(),
        isComplete: learn.getEffectiveIsComplete(),
        leitnerBins: learn.getEffectiveLeitnerBinsForUser(),
        learningStatus: learningStatus,
        learningScriptCodes: learn.getEffectiveLearningScriptCodes(),
        cardMode: 'auto',
        includeWithUserLemma: true,
        includeWithoutUserLemma: false,
      );
      if (cardsResult['success'] != true) return null;
      final filtered = cardsResult['filtered_concepts_count'] as int? ?? 0;
      final total = cardsResult['total_concepts_count'] as int? ?? 0;
      return (filtered: filtered, total: total);
    } catch (_) {
      return null;
    }
  }

  Future<({int filtered, int total})?> fetchDictPreview(
    PendingFilterSnapshot p,
  ) async {
    try {
      final total = await DictionaryService.instance.getConceptCountTotal(
        userId: dict.currentUser?.id,
      );
      final result = await DictionaryService.instance.getDictionary(
        userId: dict.currentUser?.id,
        page: 1,
        pageSize: 1,
        sortBy: dict.getSortByParameter(),
        alphabeticalSortLanguage: dict.sortLemmaLanguageForApiRequest,
        search: dict.searchQuery.trim().isNotEmpty
            ? dict.searchQuery.trim()
            : null,
        visibleLanguageCodes: dict.visibleLanguageCodes,
        topicIds: p.topicIds.toList(),
        includeWithoutTopic: p.showLemmasWithoutTopic,
        hasImages: dict.getEffectiveHasImages(),
        hasAudio: dict.getEffectiveHasAudio(),
        isComplete: dict.getEffectiveIsComplete(),
        leitnerBins: dict.getEffectiveLeitnerBinsForUser(),
        learningStatus: learningStatusParamDict(p.learningStatus),
      );
      final filtered = result['total'] as int?;
      if (filtered == null) return null;
      return (filtered: filtered, total: total);
    } catch (_) {
      return null;
    }
  }

  Future<Map<int, int>?> loadTopicCounts(
    List<Topic> topics,
    List<String> languageCodes,
  ) async {
    final currentUserId = learn.currentUser?.id;
    final topicUserPairs =
        topics.map((topic) => MapEntry(topic.id, currentUserId)).toList();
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

  if (shellTabIndex == 1) {
    if (host.dictionaryVisibilityContentKey == null) return;
    final learning = dict.targetLanguageCode;
    final peekRows = (learning != null && learning.isNotEmpty)
        ? (FilterSheetResourceCache.instance.peekLanguageScripts(learning) ??
            <Map<String, dynamic>>[])
        : <Map<String, dynamic>>[];
    final allScriptCodesFromPeek = peekRows
        .map((row) => (row['script_code'] as String?)?.toLowerCase() ?? '')
        .where((code) => code.isNotEmpty)
        .toSet();
    final scriptCodes = FilterSheetPendingScriptCodes(
      dict.selectedLearningScriptCodes.isEmpty
          ? Set<String>.from(allScriptCodesFromPeek)
          : Set<String>.from(dict.selectedLearningScriptCodes),
    );
    final trailing = DictionaryFilterSheetTrailingHost(
      learningLanguageCode: learning,
      scriptCodes: scriptCodes,
      controller: dict,
      visibilityContentKey: host.dictionaryVisibilityContentKey!,
    );
    final langs = [...dict.visibleLanguageCodes]..sort();

    showHydratingFilterSheet(
      context: context,
      filterState: dict,
      onApplyFilters: ({
        Set<int>? topicIds,
        bool? showLemmasWithoutTopic,
        Set<String>? learningStatus,
      }) async {
        final nextTopicIds = topicIds ?? dict.selectedTopicIds;
        final nextShowWithoutTopic =
            showLemmasWithoutTopic ?? dict.showLemmasWithoutTopic;
        final nextLearningStatus =
            learningStatus ?? dict.selectedLearningStatus;
        final pendingScripts =
            (learning != null && learning.isNotEmpty) ? scriptCodes.codes : null;
        final scriptChanged = pendingScripts != null &&
            !setEquals(
              Set<String>.from(pendingScripts),
              dict.selectedLearningScriptCodes,
            );
        final hasChanges = !setEquals(nextTopicIds, dict.selectedTopicIds) ||
            nextShowWithoutTopic != dict.showLemmasWithoutTopic ||
            !setEquals(nextLearningStatus, dict.selectedLearningStatus) ||
            scriptChanged;
        if (!hasChanges) return;
        dict.batchUpdateFilters(
          topicIds: topicIds,
          showLemmasWithoutTopic: showLemmasWithoutTopic,
          learningStatus: learningStatus,
          learningScriptCodes:
              pendingScripts == null ? null : Set<String>.from(pendingScripts),
        );
        host.syncLearnFromDictionaryIfPossible();
        await host.runAfterLearnSharedFilterApply();
        await persistPrefs();
      },
      topics: topicsProvider.topics,
      userId: dict.currentUser?.id,
      topicCountsLanguageCodes: langs,
      searchQuery: dict.searchQuery,
      onSearchQueryChanged: dict.setSearchQuery,
      trailingContent: trailing,
      onTrailingApplyPending: () =>
          host.dictionaryVisibilityContentKey?.currentState
              ?.applyPendingChanges(),
      countWithoutTopic: dict.totalConceptsWithoutTopic,
      appliedCountFiltered: dict.totalItems,
      appliedCountTotal: dict.totalConceptCount,
      fetchCountPreview: fetchDictPreview,
      loadTopicCounts: loadTopicCounts,
    );
    return;
  }

  // Learn tab (2)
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
  final initialScriptOpts = host.learnScriptFilterOptions.isNotEmpty
      ? host.learnScriptFilterOptions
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
          onOptionsLoaded: host.applyLearnScriptOptionsFromTrailing,
        );

  showHydratingFilterSheet(
    context: context,
    filterState: learn,
    onApplyFilters: ({
      Set<int>? topicIds,
      bool? showLemmasWithoutTopic,
      Set<String>? learningStatus,
    }) async {
      final scriptsForState = learningLang.isEmpty || allCodes.length <= 1
          ? <String>{}
          : Set<String>.from(scriptCodes.codes);
      learn.batchUpdateFilters(
        topicIds: topicIds,
        showLemmasWithoutTopic: showLemmasWithoutTopic,
        learningStatus: learningStatus,
        learningScriptCodes: learningLang.isEmpty ? null : scriptsForState,
      );
      host.syncDictionaryFromLearnIfPossible();
      await host.runAfterLearnSharedFilterApply();
      await persistPrefs();
    },
    topics: topicsProvider.topics,
    userId: learn.currentUser?.id,
    topicCountsLanguageCodes: langs,
    listenToTopicsProvider: topicsProvider,
    searchQuery: learn.searchQuery,
    onSearchQueryChanged: host.learnSearchFromFilterSheet,
    appliedCountFiltered: learn.filteredConceptsCount,
    appliedCountTotal: learn.totalConceptsCount,
    fetchCountPreview: fetchLearnPreview,
    trailingContent: scriptTrailing,
    loadTopicCounts: loadTopicCounts,
  );
}
