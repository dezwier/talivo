import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/domain/concept_topic_ids.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/dictionary_cards_drawer.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_order.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/hydrating_filter_sheet_modal.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/topics/presentation/coordinators/default_filter_sheet_topic_actions_delegate.dart';
import 'package:archipelago/src/features/topics/presentation/helpers/topic_dictionary_user_id.dart';

/// Helper class for event handlers in DictionaryScreen
class DictionaryScreenActionHelper {
  final DictionaryController controller;
  List<Language> get allLanguages => _getAllLanguages();
  List<Topic> get allTopics => _getAllTopics();
  bool get isLoadingTopics => _getIsLoadingTopics();
  final List<Language> Function() _getAllLanguages;
  final List<Topic> Function() _getAllTopics;
  final bool Function() _getIsLoadingTopics;
  final BuildContext context;
  final bool Function() mounted;
  final VoidCallback setState;
  final Future<void> Function()? persistFilterPrefs;

  DictionaryScreenActionHelper({
    required this.controller,
    required List<Language> Function() getAllLanguages,
    required List<Topic> Function() getAllTopics,
    required bool Function() getIsLoadingTopics,
    required this.context,
    required this.mounted,
    required this.setState,
    this.persistFilterPrefs,
  })  : _getAllLanguages = getAllLanguages,
        _getAllTopics = getAllTopics,
        _getIsLoadingTopics = getIsLoadingTopics;

  Future<void> showFilteringMenu({
    Widget? trailingContent,
    VoidCallback? onTrailingApplyPending,
    FilterSheetPendingScriptCodes? pendingScriptCodes,
    Future<void> Function()? onApplied,
    bool hideTopicsSection = false,
  }) async {
    await controller.refreshTotalConceptsWithoutTopic();
    if (!context.mounted) return;
    final langs = [...controller.requestVisibleLanguageCodes]..sort();
    showHydratingFilterSheet(
      context: context,
      filterState: controller,
      onApplyFilters: ({
        Set<int>? topicIds,
        bool? showLemmasWithoutTopic,
        Set<String>? learningStatus,
        Set<String>? cardKinds,
        Set<String>? wordTypes,
      }) {
        final nextTopicIds = topicIds ?? controller.selectedTopicIds;
        final nextShowWithoutTopic =
            showLemmasWithoutTopic ?? controller.showLemmasWithoutTopic;
        final nextLearningStatus =
            learningStatus ?? controller.selectedLearningStatus;
        final nextCardKinds = cardKinds ?? controller.selectedCardKinds;
        final nextWordTypes = wordTypes ?? controller.selectedWordTypes;
        final pendingScripts = pendingScriptCodes?.codes;
        final scriptChanged = pendingScripts != null &&
            !setEquals(
              Set<String>.from(pendingScripts),
              controller.selectedLearningScriptCodes,
            );
        final hasChanges = !setEquals(
                nextTopicIds, controller.selectedTopicIds) ||
            nextShowWithoutTopic != controller.showLemmasWithoutTopic ||
            !setEquals(nextLearningStatus, controller.selectedLearningStatus) ||
            !setEquals(nextCardKinds, controller.selectedCardKinds) ||
            !setEquals(nextWordTypes, controller.selectedWordTypes) ||
            scriptChanged;
        if (!hasChanges) return;
        controller.batchUpdateFilters(
          topicIds: topicIds,
          showLemmasWithoutTopic: showLemmasWithoutTopic,
          learningStatus: learningStatus,
          cardKinds: cardKinds,
          wordTypes: wordTypes,
          learningScriptCodes:
              pendingScripts == null ? null : Set<String>.from(pendingScripts),
        );
        final f = onApplied;
        if (f != null) unawaited(f());
      },
      topics: allTopics,
      userId: controller.currentUser?.id,
      topicCountsLanguageCodes: langs,
      searchQuery: controller.searchQuery,
      onSearchQueryChanged: (value) => controller.setSearchQuery(value),
      trailingContent: trailingContent,
      onTrailingApplyPending: onTrailingApplyPending,
      countWithoutTopic: controller.totalConceptsWithoutTopic,
      onRefreshCountWithoutTopic: () async {
        await controller.refreshTotalConceptsWithoutTopic();
        return controller.totalConceptsWithoutTopic;
      },
      appliedCountFiltered: controller.totalItems,
      appliedCountTotal: controller.totalConceptCount,
      hideHeaderCountsUntilFirstPreview: true,
      hideTopicsSection: hideTopicsSection,
      fetchCountPreview: (pending) async {
        try {
          final total = await DictionaryService.instance.getConceptCountTotal(
            userId: controller.currentUser?.id,
          );
          final visibleTopicIds = FilterSheetTopicOrder.visibleFilterTopicIds(
            allTopics,
            userId: controller.currentUser?.id,
          );
          final result = await DictionaryService.instance.getDictionary(
            userId: controller.currentUser?.id,
            page: 1,
            pageSize: 1,
            sortBy: controller.getSortByParameter(),
            alphabeticalSortLanguage: controller.sortLemmaLanguageForApiRequest,
            search: controller.searchQuery.trim().isNotEmpty
                ? controller.searchQuery.trim()
                : null,
            visibleLanguageCodes: controller.requestVisibleLanguageCodes,
            topicIds: ConceptFilterSheetPrefs.topicIdsForApi(
              selectedTopicIds: pending.topicIds,
              allAvailableTopicIds: visibleTopicIds,
              includeWithoutTopic: pending.showLemmasWithoutTopic,
            ),
            availableTopicIds: ConceptFilterSheetPrefs.availableTopicIdsForApi(
              selectedTopicIds: pending.topicIds,
              allAvailableTopicIds: visibleTopicIds,
            ),
            includeWithoutTopic: pending.showLemmasWithoutTopic,
            hasImages: controller.getEffectiveHasImages(),
            hasAudio: controller.getEffectiveHasAudio(),
            isComplete: controller.getEffectiveIsComplete(),
            leitnerBins: controller.getEffectiveLeitnerBinsForUser(),
            learningStatus: learningStatusParam(pending.learningStatus),
            cardKinds: cardKindsParam(pending.cardKinds),
            wordTypes: effectiveWordTypesParam(
              selectedWordTypes: pending.wordTypes,
              selectedCardKinds: pending.cardKinds,
            ),
            includeTotalCount: true,
          );
          final filtered = result['total'] as int?;
          if (filtered == null) return null;
          return (filtered: filtered, total: total);
        } catch (_) {
          return null;
        }
      },
      topicActionsDelegate: const DefaultFilterSheetTopicActionsDelegate(),
      onOpenCardsWithoutTopic: (sheetContext, pending) {
        final user = controller.currentUser;
        if (user == null) return;
        final l10n = AppLocalizations.of(sheetContext)!;
        showDictionaryCardsDrawer(
          context: sheetContext,
          currentUser: user,
          title: l10n.filterNoTopicChip,
          totalItemsLabel: controller.totalConceptsWithoutTopic,
          dictionaryUserId: user.id,
          topicIds: const <int>[],
          includeWithoutTopic: true,
          leitnerBins: controller.getEffectiveLeitnerBinsForUser(),
          learningStatus: learningStatusParam(pending.learningStatus),
          cardKinds: cardKindsParam(pending.cardKinds),
          wordTypes: effectiveWordTypesParam(
            selectedWordTypes: pending.wordTypes,
            selectedCardKinds: pending.cardKinds,
          ),
          search: controller.searchQuery.trim().isEmpty
              ? null
              : controller.searchQuery.trim(),
          hasImages: controller.getEffectiveHasImages(),
          hasAudio: controller.getEffectiveHasAudio(),
          isComplete: controller.getEffectiveIsComplete(),
          canEditCards: true,
        );
      },
      loadTopicCounts: (topics, languageCodes) async {
        final topicUserPairs = topicUserPairsForDictionaryCounts(
          topics,
          controller.currentUser?.id,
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
      },
    );
  }

  Future<void> handleEdit(PairedDictionaryItem item,
      void Function()? onEditDoneWithoutRegen) async {
    final result = await showEditConceptDrawer(
      context,
      item,
      onDelete: handleDelete,
    );

    if (result?.success != true || !context.mounted) return;
    final savedResult = result!;
    onEditDoneWithoutRegen?.call();
    if (context.mounted) {
      AppSnackbar.showSuccess(
        context,
        savedResult.closeMessage.isNotEmpty
            ? savedResult.closeMessage
            : 'Changes saved.',
        duration: const Duration(seconds: 4),
      );
    }
    // Always refresh the row so concept-level fields (description, attribution,
    // term, topics, photo date) match the server — not only when lemmas regenerate.
    if (context.mounted) {
      final topicIds = topicIdsFromConceptTopicMaps(item.topics);
      if (controller.enableFiltersForConceptTopics(
        topicIds: topicIds,
        hasNoTopic: topicIds.isEmpty,
      )) {
        final persist = persistFilterPrefs;
        if (persist != null) unawaited(persist());
      }
      final processingStore =
          Provider.of<CardProcessingStore>(context, listen: false);
      processingStore.recordInPlaceActivity(item.conceptId);
      await controller.refreshConceptItem(item.conceptId);
    }
    if (savedResult.hadLemmaMutations) {
      if (!context.mounted) return;
      final processingStore =
          Provider.of<CardProcessingStore>(context, listen: false);
      processingStore.recordInPlaceActivity(item.conceptId);
      processingStore.addEditInProgress(item.conceptId);
      runEditGenerationInBackground(
        result: savedResult,
        conceptId: item.conceptId,
        userId: item.userId,
      ).whenComplete(() {
        processingStore.removeEditInProgress(item.conceptId);
        if (context.mounted) {
          controller.refreshConceptItem(item.conceptId);
        }
      });
    }
  }

  Future<void> handleDelete(PairedDictionaryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const DeleteDictionaryDialog(),
    );

    if (confirmed == true && context.mounted) {
      final processingStore =
          Provider.of<CardProcessingStore>(context, listen: false);
      final success = await controller.deleteItem(
        item,
        processingStore: processingStore,
      );

      if (!context.mounted) return;
      if (success) {
        final navigator = Navigator.of(context);
        // Close edit + concept drawers when delete originated from edit.
        await navigator.maybePop();
        if (!context.mounted) return;
        await navigator.maybePop();
      }
      if (!context.mounted) return;
      if (success) {
        AppSnackbar.showSuccess(
          context,
          AppLocalizations.of(context)!.topicsTranslationDeletedSuccess,
        );
      } else {
        AppSnackbar.showError(
            context, controller.errorMessage ?? 'Failed to delete translation');
      }
    }
  }

  void handleItemTap(PairedDictionaryItem item) {
    // Concept drawer removed: card taps intentionally do nothing.
  }
}
