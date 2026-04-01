import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_manager.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/filter_sheet.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_drawer.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';

/// Helper class for event handlers in DictionaryScreen
class DictionaryScreenHandlersHelper {
  final DictionaryController controller;
  final LanguageVisibilityManager languageVisibilityManager;
  List<Language> get allLanguages => _getAllLanguages();
  List<Topic> get allTopics => _getAllTopics();
  bool get isLoadingTopics => _getIsLoadingTopics();
  final List<Language> Function() _getAllLanguages;
  final List<Topic> Function() _getAllTopics;
  final bool Function() _getIsLoadingTopics;
  final bool showDescription;
  final bool showExtraInfo;
  final bool showConceptInfo;
  final Function(bool) setShowDescription;
  final Function(bool) setShowExtraInfo;
  final Function(bool) setShowConceptInfo;
  final BuildContext context;
  final bool Function() mounted;
  final VoidCallback setState;

  DictionaryScreenHandlersHelper({
    required this.controller,
    required this.languageVisibilityManager,
    required List<Language> Function() getAllLanguages,
    required List<Topic> Function() getAllTopics,
    required bool Function() getIsLoadingTopics,
    required this.showDescription,
    required this.showExtraInfo,
    required this.showConceptInfo,
    required this.setShowDescription,
    required this.setShowExtraInfo,
    required this.setShowConceptInfo,
    required this.context,
    required this.mounted,
    required this.setState,
  })  : _getAllLanguages = getAllLanguages,
        _getAllTopics = getAllTopics,
        _getIsLoadingTopics = getIsLoadingTopics;

  static String? _learningStatusParam(Set<String> selected) {
    const allStatuses = {'new', 'due', 'practiced', 'graduated'};
    if (selected.isEmpty) return null;
    if (selected.length == allStatuses.length &&
        selected.containsAll(allStatuses) &&
        allStatuses.containsAll(selected)) {
      return null;
    }
    return (selected.toList()..sort()).join(',');
  }

  Future<void> showFilteringMenu({
    Widget? trailingContent,
    VoidCallback? onTrailingApplyPending,
  }) async {
    Map<int, int>? topicCounts;
    final topicUserPairs = allTopics
        .map((topic) => MapEntry(topic.id, topic.createdByUserId))
        .toList();
    if (topicUserPairs.isNotEmpty) {
      final countsResult = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: controller.visibleLanguageCodes,
      );
      final counts = countsResult?['counts'] as Map<String, int>?;
      if (counts != null) {
        topicCounts = Map<int, int>.fromEntries(
          counts.entries
              .map((entry) => MapEntry(int.parse(entry.key), entry.value)),
        );
      }
    }

    showFilterSheet(
      context: context,
      filterState: controller,
      onApplyFilters: ({
        Set<int>? topicIds,
        bool? showLemmasWithoutTopic,
        Set<String>? learningStatus,
      }) {
        controller.batchUpdateFilters(
          topicIds: topicIds,
          showLemmasWithoutTopic: showLemmasWithoutTopic,
          learningStatus: learningStatus,
        );
      },
      topics: allTopics,
      isLoadingTopics: isLoadingTopics,
      userId: controller.currentUser?.id,
      searchQuery: controller.searchQuery,
      onSearchQueryChanged: (value) => controller.setSearchQuery(value),
      trailingContent: trailingContent,
      onTrailingApplyPending: onTrailingApplyPending,
      countWithoutTopic: controller.totalConceptsWithoutTopic,
      topicCounts: topicCounts,
      appliedCountFiltered: controller.totalItems,
      appliedCountTotal: controller.totalConceptCount,
      fetchCountPreview: (pending) async {
        try {
          final total = await DictionaryService.instance.getConceptCountTotal(
            userId: controller.currentUser?.id,
          );
          final result = await DictionaryService.instance.getDictionary(
            userId: controller.currentUser?.id,
            page: 1,
            pageSize: 1,
            sortBy: controller.getSortByParameter(),
            search: controller.searchQuery.trim().isNotEmpty
                ? controller.searchQuery.trim()
                : null,
            visibleLanguageCodes: controller.visibleLanguageCodes,
            topicIds: pending.topicIds.toList(),
            includeWithoutTopic: pending.showLemmasWithoutTopic,
            hasImages: controller.getEffectiveHasImages(),
            hasAudio: controller.getEffectiveHasAudio(),
            isComplete: controller.getEffectiveIsComplete(),
            leitnerBins: controller.getEffectiveLeitnerBinsForUser(),
            learningStatus: _learningStatusParam(pending.learningStatus),
          );
          final filtered = result['total'] as int?;
          if (filtered == null) return null;
          return (filtered: filtered, total: total);
        } catch (_) {
          return null;
        }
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

    if (result?.success != true || !mounted()) return;
    final savedResult = result!;
    onEditDoneWithoutRegen?.call();
    if (mounted()) {
      AppSnackbar.showSuccess(
        context,
        savedResult.closeMessage.isNotEmpty
            ? savedResult.closeMessage
            : 'Changes saved.',
        duration: const Duration(seconds: 4),
      );
    }
    if (savedResult.hadLemmaMutations) {
      final processingStore =
          Provider.of<CardProcessingStore>(context, listen: false);
      processingStore.addEditInProgress(item.conceptId);
      runEditGenerationInBackground(
        result: savedResult,
        conceptId: item.conceptId,
        userId: item.userId,
      ).whenComplete(() {
        processingStore.removeEditInProgress(item.conceptId);
        if (mounted()) {
          Provider.of<UserNotificationStore>(context, listen: false).refresh();
          controller.refresh();
        }
      });
    }
  }

  Future<void> handleDelete(PairedDictionaryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const DeleteDictionaryDialog(),
    );

    if (confirmed == true && mounted()) {
      final success = await controller.deleteItem(item);

      if (mounted()) {
        if (success) {
          final navigator = Navigator.of(context);
          // Close edit + concept drawers when delete originated from edit.
          await navigator.maybePop();
          await navigator.maybePop();
        }
        if (success) {
          AppSnackbar.showSuccess(context, 'Translation deleted successfully');
        } else {
          AppSnackbar.showError(context,
              controller.errorMessage ?? 'Failed to delete translation');
        }
      }
    }
  }

  void handleItemTap(PairedDictionaryItem item) {
    _showConceptDrawerForItem(item);
  }

  void _showConceptDrawerForItem(PairedDictionaryItem item) {
    final currentUser = controller.currentUser;
    final allTopics = _getAllTopics();
    final itemTopicIds =
        item.topics.map((t) => t['id'] as int?).whereType<int>().toSet();
    final canEditCardsInTopic = currentUser != null &&
        allTopics.any((t) =>
            (t.createdByUserId == currentUser.id || t.userShared == true) &&
            itemTopicIds.contains(t.id));

    showConceptDrawer(
      context,
      conceptId: item.conceptId,
      languageVisibility: languageVisibilityManager.languageVisibility,
      languagesToShow: languageVisibilityManager.languagesToShow,
      targetLanguageCode: controller.targetLanguageCode,
      sourceLanguageCode: controller.sourceLanguageCode,
      onEdit: (drawerItem, onEditDoneWithoutRegen) =>
          handleEdit(drawerItem ?? item, onEditDoneWithoutRegen),
      onDelete: (_) => handleDelete(item),
      onLearn: (_) {
        Navigator.of(context).pop();
        SingleConceptLessonNotifier().request(item.conceptId);
      },
      onItemUpdated: () => handleItemUpdated(item),
      userId: currentUser?.id,
      canEditCardsInTopic: canEditCardsInTopic,
    );
  }

  Future<void> handleItemUpdated(PairedDictionaryItem item) async {
    // Refresh the dictionary list to get updated item
    await controller.refresh();

    // The drawer will reload the concept data itself via its onItemUpdated callback
    // No need to close and reopen - the drawer handles its own refresh
  }
}
