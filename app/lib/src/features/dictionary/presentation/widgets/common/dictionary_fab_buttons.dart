import 'package:flutter/material.dart';

class DictionaryFabButtons extends StatelessWidget {
  final VoidCallback onFilteringPressed;
  final VoidCallback? onGenerateLemmasPressed;
  final VoidCallback? onExportPressed;
  final bool isLoadingConcepts;
  final bool isLoadingExport;
  final Key? filterButtonKey;

  const DictionaryFabButtons({
    super.key,
    required this.onFilteringPressed,
    this.onGenerateLemmasPressed,
    this.onExportPressed,
    this.isLoadingConcepts = false,
    this.isLoadingExport = false,
    this.filterButtonKey,
  });

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      // Generate lemmas button (always enabled to allow viewing progress)
      FloatingActionButton.small(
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
    // Export button (subscribers only; hidden when onExportPressed is null)
    if (onExportPressed != null) {
      children.add(const SizedBox(height: 4));
      children.add(
        FloatingActionButton.small(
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
    // Filter button (topics, status, search + visibility options on dictionary)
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

