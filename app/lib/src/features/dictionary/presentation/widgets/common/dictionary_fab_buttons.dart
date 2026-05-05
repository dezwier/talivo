import 'package:flutter/material.dart';

class DictionaryFabButtons extends StatelessWidget {
  final VoidCallback? onFilteringPressed;
  /// When false, the filter FAB is hidden (e.g. when logged out).
  final bool showFilterFab;
  /// Cards hub: toggle learning vs testing flashcard stack.
  final bool showFlashcardStackFab;
  /// When [showFlashcardStackFab], true means testing (reproduction front / immersion back).
  final bool flashcardsTestingMode;
  final VoidCallback? onFlashcardStackModePressed;
  final String flashcardStackFabLearningTooltip;
  final String flashcardStackFabTestingTooltip;
  final VoidCallback? onExportPressed;
  final bool isLoadingExport;
  final Key? filterButtonKey;
  final Key? exportButtonKey;

  const DictionaryFabButtons({
    super.key,
    this.onFilteringPressed,
    this.showFilterFab = true,
    this.showFlashcardStackFab = false,
    this.flashcardsTestingMode = false,
    this.onFlashcardStackModePressed,
    this.flashcardStackFabLearningTooltip = '',
    this.flashcardStackFabTestingTooltip = '',
    this.onExportPressed,
    this.isLoadingExport = false,
    this.filterButtonKey,
    this.exportButtonKey,
  });

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];

    void addSpacingBeforeNext() {
      if (children.isNotEmpty) {
        children.add(const SizedBox(height: 4));
      }
    }

    // Filter (topics, status, search + sort/language visibility on dictionary)
    if (showFilterFab && onFilteringPressed != null) {
      addSpacingBeforeNext();
      children.add(
        FloatingActionButton.small(
          key: filterButtonKey,
          heroTag: 'filtering_fab',
          onPressed: onFilteringPressed,
          tooltip: 'Filter',
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          child: const Icon(Icons.filter_list),
        ),
      );
    }

    if (showFlashcardStackFab && onFlashcardStackModePressed != null) {
      addSpacingBeforeNext();
      final testing = flashcardsTestingMode;
      children.add(
        FloatingActionButton.small(
          heroTag: 'flashcard_stack_mode_fab',
          onPressed: onFlashcardStackModePressed,
          tooltip: testing
              ? flashcardStackFabLearningTooltip
              : flashcardStackFabTestingTooltip,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          child: Icon(testing ? Icons.school : Icons.menu_book),
        ),
      );
    }

    // Export last (lowest on screen); hidden when onExportPressed is null
    if (onExportPressed != null) {
      addSpacingBeforeNext();
      children.add(
        FloatingActionButton.small(
          key: exportButtonKey,
          heroTag: 'export_fab',
          onPressed: isLoadingExport ? null : onExportPressed,
          tooltip: 'Export Flashcards',
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          child: isLoadingExport
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Icon(Icons.file_download),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

