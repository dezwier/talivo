import 'package:flutter/material.dart';

class DictionaryFabButtons extends StatelessWidget {
  final VoidCallback? onFilteringPressed;
  /// When false, the generate lemmas FAB is hidden (e.g. when 0 cards would be impacted).
  final bool showGenerateFab;
  /// When false, the filter FAB is hidden (e.g. when logged out).
  final bool showFilterFab;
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
    final children = <Widget>[
      if (showGenerateFab)
        FloatingActionButton.small(
          key: generateButtonKey,
          heroTag: 'generate_lemmas_fab',
          onPressed: onGenerateLemmasPressed,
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
          tooltip: 'Generate Lemmas',
        ),
    ];
    // Export button (shown to all; hidden when onExportPressed is null)
    if (onExportPressed != null) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 4));
      children.add(
        FloatingActionButton.small(
          key: exportButtonKey,
          heroTag: 'export_fab',
          onPressed: (isLoadingConcepts || isLoadingExport) ? null : onExportPressed,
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
          tooltip: 'Export Flashcards',
        ),
      );
      children.add(const SizedBox(height: 4));
    }
    // Filter button (topics, status, search + sort/language visibility on dictionary)
    if (showFilterFab && onFilteringPressed != null) {
      children.add(
        FloatingActionButton.small(
          key: filterButtonKey,
          heroTag: 'filtering_fab',
          onPressed: onFilteringPressed,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          child: const Icon(Icons.filter_list),
          tooltip: 'Filter',
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

