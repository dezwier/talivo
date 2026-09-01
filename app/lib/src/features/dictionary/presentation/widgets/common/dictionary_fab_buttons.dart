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
  final VoidCallback? onBackToTopPressed;
  final bool isLoadingExport;
  final Key? filterButtonKey;
  final Key? exportButtonKey;
  final Key? flashcardStackModeButtonKey;
  final Key? createButtonKey;
  final VoidCallback? onCreatePressed;
  final String createFabTooltip;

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
    this.onBackToTopPressed,
    this.isLoadingExport = false,
    this.filterButtonKey,
    this.exportButtonKey,
    this.flashcardStackModeButtonKey,
    this.createButtonKey,
    this.onCreatePressed,
    this.createFabTooltip = '',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          backgroundColor:
              Theme.of(context).colorScheme.surfaceContainerHighest,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          child: const Icon(Icons.filter_list),
        ),
      );
    }

    if (showFlashcardStackFab && onFlashcardStackModePressed != null) {
      addSpacingBeforeNext();
      final testing = flashcardsTestingMode;
      final modeTooltipMessage = testing
          ? flashcardStackFabLearningTooltip
          : flashcardStackFabTestingTooltip;
      final lightTooltip = theme.brightness == Brightness.light;
      children.add(
        Tooltip(
          message: modeTooltipMessage,
          decoration: BoxDecoration(
            color: lightTooltip
                ? theme.colorScheme.surface.withValues(alpha: 1)
                : theme.colorScheme.inverseSurface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: lightTooltip
                  ? theme.colorScheme.outline.withValues(alpha: 0.3)
                  : Colors.transparent,
            ),
          ),
          textStyle: theme.textTheme.bodySmall?.copyWith(
            color: lightTooltip
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onInverseSurface,
          ),
          child: FloatingActionButton.small(
            key: flashcardStackModeButtonKey,
            heroTag: 'flashcard_stack_mode_fab',
            onPressed: onFlashcardStackModePressed,
            backgroundColor:
                Theme.of(context).colorScheme.surfaceContainerHighest,
            foregroundColor: Theme.of(context).colorScheme.onSurface,
            child: Icon(testing ? Icons.school : Icons.menu_book),
          ),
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
          backgroundColor:
              Theme.of(context).colorScheme.surfaceContainerHighest,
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

    if (onBackToTopPressed != null) {
      addSpacingBeforeNext();
      children.add(
        FloatingActionButton.small(
          heroTag: 'back_to_topic_decks_fab',
          onPressed: onBackToTopPressed,
          tooltip: 'Back to decks',
          backgroundColor:
              Theme.of(context).colorScheme.surfaceContainerHighest,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          child: const Icon(Icons.keyboard_arrow_up),
        ),
      );
    }

    if (onCreatePressed != null) {
      addSpacingBeforeNext();
      children.add(
        FloatingActionButton(
          key: createButtonKey,
          heroTag: 'create_cards_fab',
          onPressed: onCreatePressed,
          tooltip: createFabTooltip.isNotEmpty ? createFabTooltip : 'Create',
          backgroundColor: Theme.of(context).colorScheme.primary,
          foregroundColor: Theme.of(context).colorScheme.onPrimary,
          child: const Icon(Icons.add),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}
