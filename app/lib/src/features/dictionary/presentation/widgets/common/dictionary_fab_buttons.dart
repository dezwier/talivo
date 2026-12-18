import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/floating_round_button.dart';

/// The Cards screen's floating buttons, round ([FloatingRoundButton]): Apple's glass where its
/// tab bar is glass, else drawn circles; the main action (create) larger, in the primary colour.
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
    final children = <Widget>[];

    void add(Widget button) {
      // Round buttons in a column, as on iOS: room between them, not touching.
      if (children.isNotEmpty) children.add(const SizedBox(height: 10));
      children.add(button);
    }

    // Filter (topics, status, search + sort/language visibility on dictionary)
    if (showFilterFab && onFilteringPressed != null) {
      add(FloatingRoundButton(
        key: filterButtonKey,
        symbol: 'line.3.horizontal.decrease',
        icon: Icons.filter_list,
        tooltip: 'Filter',
        onPressed: onFilteringPressed,
      ));
    }

    if (showFlashcardStackFab && onFlashcardStackModePressed != null) {
      final testing = flashcardsTestingMode;
      add(FloatingRoundButton(
        key: flashcardStackModeButtonKey,
        symbol: testing ? 'graduationcap' : 'book',
        icon: testing ? Icons.school : Icons.menu_book,
        tooltip: testing
            ? flashcardStackFabLearningTooltip
            : flashcardStackFabTestingTooltip,
        onPressed: onFlashcardStackModePressed,
      ));
    }

    // Export last (lowest on screen); hidden when onExportPressed is null
    if (onExportPressed != null) {
      add(FloatingRoundButton(
        key: exportButtonKey,
        symbol: 'square.and.arrow.down',
        icon: Icons.file_download,
        tooltip: 'Export Flashcards',
        busy: isLoadingExport,
        onPressed: onExportPressed,
      ));
    }

    if (onBackToTopPressed != null) {
      add(FloatingRoundButton(
        symbol: 'chevron.up',
        icon: Icons.keyboard_arrow_up,
        tooltip: 'Back to decks',
        onPressed: onBackToTopPressed,
      ));
    }

    if (onCreatePressed != null) {
      add(FloatingRoundButton(
        key: createButtonKey,
        symbol: 'plus',
        icon: Icons.add,
        tooltip: createFabTooltip.isNotEmpty ? createFabTooltip : 'Create',
        prominent: true,
        onPressed: onCreatePressed,
      ));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: children,
    );
  }
}
