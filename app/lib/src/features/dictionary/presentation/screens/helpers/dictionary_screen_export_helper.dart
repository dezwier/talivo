import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart'
    show DictionaryController;
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_helper.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/flashcard_export.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/export_flashcards_drawer.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';

/// Helper class for export functionality in DictionaryScreen
class DictionaryScreenExportHelper {
  final DictionaryController controller;
  final LanguageVisibilityHelper languageVisibilityManager;
  List<Language> get allLanguages => _getAllLanguages();
  final List<Language> Function() _getAllLanguages;
  final bool Function() getIsLoadingExport;
  final Function(bool) setIsLoadingExport;
  final BuildContext context;
  final bool Function() mounted;
  final VoidCallback setState;
  final bool Function() getIsSubscriber;
  final VoidCallback? onOpenPremiumDrawer;

  DictionaryScreenExportHelper({
    required this.controller,
    required this.languageVisibilityManager,
    required List<Language> Function() getAllLanguages,
    required this.getIsLoadingExport,
    required this.setIsLoadingExport,
    required this.context,
    required this.mounted,
    required this.setState,
    required this.getIsSubscriber,
    this.onOpenPremiumDrawer,
  }) : _getAllLanguages = getAllLanguages;

  /// Concept ids matching the current filters, in the list's "recent" order, at most [limit]
  /// (an export's cap), and how many cards the filters match in all.
  /// Used so the drawer can open immediately and show loading while this runs.
  Future<({List<int> ids, int total})> fetchConceptIdsForExport({
    int limit = FlashcardExportList.defaultMaxCards,
  }) async {
    final visibleLanguageCodes =
        languageVisibilityManager.getVisibleLanguageCodes();
    final conceptIds = <int>[];
    final seen = <int>{};
    int? total;
    int currentPage = 1;
    bool hasMorePages = true;
    final effectiveTopicIds = controller.getTopicIdsForApi();
    final availableTopicIds = controller.getAvailableTopicIdsForApi();

    while (hasMorePages && conceptIds.length < limit) {
      final result = await DictionaryService.instance.getDictionary(
        userId: controller.currentUser?.id,
        page: currentPage,
        pageSize: 100,
        // A stable order: the list's default 'random' reshuffles every page,
        // so paging it skips about a third of a large deck. Only the ids matter.
        sortBy: 'recent',
        alphabeticalSortLanguage: controller.sortLemmaLanguageForApiRequest,
        search: controller.searchQuery.trim().isNotEmpty
            ? controller.searchQuery.trim()
            : null,
        visibleLanguageCodes: visibleLanguageCodes,
        topicIds: effectiveTopicIds,
        availableTopicIds: availableTopicIds,
        includeWithoutTopic: controller.showLemmasWithoutTopic,
        hasImages: controller.getEffectiveHasImages(),
        hasAudio: controller.getEffectiveHasAudio(),
        isComplete: controller.getEffectiveIsComplete(),
        leitnerBins: controller.getEffectiveLeitnerBinsForUser(),
        learningStatus: controller.getEffectiveLearningStatus(),
        cardKinds: controller.getEffectiveCardKinds(),
        wordTypes: controller.getEffectiveWordTypes(),
        // The real count once, for "your filters match N cards" past the cap.
        includeTotalCount: currentPage == 1,
      );
      if (currentPage == 1) total = result['total'] as int?;

      final List<dynamic>? itemsData = result['items'] as List<dynamic>?;
      if (itemsData == null) break;
      for (final item in itemsData) {
        final conceptId = (item as Map<String, dynamic>)['concept_id'] as int?;
        if (conceptId != null && conceptIds.length < limit && seen.add(conceptId)) {
          conceptIds.add(conceptId);
        }
      }
      hasMorePages = result['has_next'] as bool? ?? false;
      currentPage++;
    }

    return (
      ids: conceptIds,
      total: (total == null || total < conceptIds.length) ? conceptIds.length : total,
    );
  }

  void showExportDrawer() {
    if (!context.mounted) return;
    // Match dictionary cards: learning (target) on front, native (source) on back.
    showExportFlashcardsDrawer(
      context: context,
      fetchConceptIds: fetchConceptIdsForExport,
      nativeLanguageCode: controller.sourceLanguageCode,
      learningLanguageCode: controller.targetLanguageCode,
      allLanguages: _getAllLanguages(),
      isSubscriber: getIsSubscriber(),
      onOpenPremiumDrawer: onOpenPremiumDrawer,
      learningScriptCodes: controller.getEffectiveLearningScriptCodes(),
      // One topic filtered: its name heads the title card.
      topicId: controller.selectedTopicIds.length == 1 ? controller.selectedTopicIds.first : null,
    );
  }
}
