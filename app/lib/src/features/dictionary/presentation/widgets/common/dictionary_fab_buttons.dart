import 'package:flutter/material.dart';

class DictionaryFabButtons extends StatelessWidget {
  final VoidCallback? onFilteringPressed;
  /// When false, the generate lemmas FAB is hidden (e.g. when 0 cards would be impacted).
  final bool showGenerateFab;
  /// When false, the filter FAB is hidden (e.g. when logged out).
  final bool showFilterFab;
  /// Cards hub: toggle learning vs testing flashcard stack.
  final bool showFlashcardStackFab;
  /// When [showFlashcardStackFab], true means testing (reproduction front / immersion back).
  final bool flashcardsTestingMode;
  final VoidCallback? onFlashcardStackModePressed;
  final String flashcardStackFabLearningTooltip;
  final String flashcardStackFabTestingTooltip;
  final VoidCallback? onGenerateLemmasPressed;
  final VoidCallback? onExportPressed;
  final bool isLoadingConcepts;
  final bool isLoadingExport;
  final Key? filterButtonKey;
  final Key? generateButtonKey;
  final Key? exportButtonKey;

  const DictionaryFabButtons({
    super.key,
    this.onFilteringPressed,
    this.showGenerateFab = true,
    this.showFilterFab = true,
    this.showFlashcardStackFab = false,
    this.flashcardsTestingMode = false,
    this.onFlashcardStackModePressed,
    this.flashcardStackFabLearningTooltip = '',
    this.flashcardStackFabTestingTooltip = '',
    this.onGenerateLemmasPressed,
    this.onExportPressed,
    this.isLoadingConcepts = false,
    this.isLoadingExport = false,
    this.filterButtonKey,
    this.generateButtonKey,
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

    if (showGenerateFab) {
      children.add(
        FloatingActionButton.small(
          key: generateButtonKey,
          heroTag: 'generate_lemmas_fab',
          onPressed: onGenerateLemmasPressed,
          tooltip: 'Generate Lemmas',
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          child: isLoadingConcepts
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Icon(Icons.auto_awesome),
        ),
      );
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
          onPressed: (isLoadingConcepts || isLoadingExport) ? null : onExportPressed,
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

