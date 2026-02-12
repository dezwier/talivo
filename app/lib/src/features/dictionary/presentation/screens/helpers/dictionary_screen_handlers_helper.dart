import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_manager.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/filter_sheet.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/sheets/visibility_options_sheet.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_drawer.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/providers/task_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';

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
  }) : _getAllLanguages = getAllLanguages,
       _getAllTopics = getAllTopics,
       _getIsLoadingTopics = getIsLoadingTopics;

  Future<void> showFilteringMenu({
    Widget? trailingContent,
    VoidCallback? onTrailingApplyPending,
  }) async {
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
    );
  }

  Future<void> handleEdit(PairedDictionaryItem item, void Function()? onEditDoneWithoutRegen) async {
    final result = await showDialog<EditResult>(
      context: context,
      builder: (context) => EditConceptScreen(item: item),
    );

    if (result?.success != true || !mounted()) return;
    if (result!.phraseChanged) {
      if (mounted()) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('You\'ll be notified when the card is updated.'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      }
      final store = Provider.of<TaskNotificationStore>(context, listen: false);
      final processingStore = Provider.of<CardProcessingStore>(context, listen: false);
      Navigator.of(context).pop(); // close drawer immediately
      processingStore.addEditInProgress(item.conceptId);
      runPostEditRegenAndAudio(item).then((_) {
        store.addCompleted(
          HeavyTaskType.cardEdited,
          payload: {'conceptId': item.conceptId, 'conceptTerm': item.conceptTerm ?? ''},
        );
        if (mounted()) controller.refresh();
      }).whenComplete(() {
        processingStore.removeEditInProgress(item.conceptId);
      });
    } else {
      onEditDoneWithoutRegen?.call();
      if (mounted()) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Changes saved.'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
      }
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
          Navigator.of(context).pop(); // Close concept drawer
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? 'Translation deleted successfully'
                  : controller.errorMessage ?? 'Failed to delete translation',
            ),
            backgroundColor: success
                ? null
                : Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  void handleItemTap(PairedDictionaryItem item) {
    _showConceptDrawerForItem(item);
  }

  void _showConceptDrawerForItem(PairedDictionaryItem item) {
    showConceptDrawer(
      context,
      conceptId: item.conceptId,
      languageVisibility: languageVisibilityManager.languageVisibility,
      languagesToShow: languageVisibilityManager.languagesToShow,
      targetLanguageCode: controller.targetLanguageCode,
      onEdit: (_, onEditDoneWithoutRegen) => handleEdit(item, onEditDoneWithoutRegen),
      onDelete: (_) => handleDelete(item),
      onItemUpdated: () => handleItemUpdated(item),
      userId: controller.currentUser?.id,
    );
  }

  Future<void> handleItemUpdated(PairedDictionaryItem item) async {
    // Refresh the dictionary list to get updated item
    await controller.refresh();
    
    // The drawer will reload the concept data itself via its onItemUpdated callback
    // No need to close and reopen - the drawer handles its own refresh
  }
}

