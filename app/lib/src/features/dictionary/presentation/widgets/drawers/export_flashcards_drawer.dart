import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/dictionary/data/flashcard_export_service.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Bottom drawer for confirming export of completed concepts as flashcards (A7).
/// Always uses native language on front, learning language on back.
/// Concept IDs are fetched only when the user presses Export.
class ExportFlashcardsDrawer extends StatefulWidget {
  /// Called when user presses Export; returns concept IDs matching current filters.
  final Future<List<int>> Function() fetchConceptIds;
  /// User's native language code (front of cards).
  final String? nativeLanguageCode;
  /// User's learning language code (back of cards).
  final String? learningLanguageCode;

  final ScrollController? scrollController;

  const ExportFlashcardsDrawer({
    super.key,
    required this.fetchConceptIds,
    required this.nativeLanguageCode,
    required this.learningLanguageCode,
    this.scrollController,
  });

  @override
  State<ExportFlashcardsDrawer> createState() => _ExportFlashcardsDrawerState();
}

class _ExportFlashcardsDrawerState extends State<ExportFlashcardsDrawer> {
  bool _isExporting = false;

  Future<void> _onExportPressed() async {
    final native = widget.nativeLanguageCode;
    final learning = widget.learningLanguageCode;
    if (native == null || native.isEmpty || learning == null || learning.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Set your native and learning language in Profile to export'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    if (_isExporting) return;

    setState(() => _isExporting = true);

    try {
      final conceptIds = await widget.fetchConceptIds();
      if (!mounted) return;
      if (conceptIds.isEmpty) {
        setState(() => _isExporting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No concepts found to export with current filters'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Exporting…'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );

      final result = await FlashcardExportService.exportFlashcardsPdf(
        conceptIds: conceptIds,
        languagesFront: [native],
        languagesBack: [learning],
      );

      if (!mounted) return;

      setState(() => _isExporting = false);

      final success = result['success'] == true;
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Flashcards exported successfully'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                result['message'] as String? ?? 'Failed to export flashcards'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isExporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canExport = widget.nativeLanguageCode != null &&
        widget.nativeLanguageCode!.isNotEmpty &&
        widget.learningLanguageCode != null &&
        widget.learningLanguageCode!.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = widget.scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle bar
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Title
              Padding(
                padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
                child: Row(
                  children: [
                    Text(
                      'Export Flashcards',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              // Content
              Flexible(
                child: SingleChildScrollView(
                  controller: widget.scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 16),
                      // Info box (same style as generate: primaryContainer = grey/muted)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'What will be exported?',
                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(context).colorScheme.primary,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Concepts matching your current filters will be exported as A7 cards. Native language on front, learning language on back.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 8),
                            if (canExport) ...[
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  Text(
                                    'Front:',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      (widget.nativeLanguageCode ?? '').toUpperCase(),
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Text(
                                    'Back:',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      (widget.learningLanguageCode ?? '').toUpperCase(),
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ] else ...[
                              Text(
                                'Set your native and learning language in Profile to export.',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context).colorScheme.error,
                                    ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: (canExport && !_isExporting) ? _onExportPressed : null,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _isExporting
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                  ),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.file_download),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Export',
                                      style: TextStyle(
                                        fontSize: AppTypography.scaleFontSize(16),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Helper function to show the export flashcards bottom drawer.
/// Concept IDs are fetched only when the user presses Export.
void showExportFlashcardsDrawer({
  required BuildContext context,
  required Future<List<int>> Function() fetchConceptIds,
  required String? nativeLanguageCode,
  required String? learningLanguageCode,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => ExportFlashcardsDrawer(
        fetchConceptIds: fetchConceptIds,
        nativeLanguageCode: nativeLanguageCode,
        learningLanguageCode: learningLanguageCode,
        scrollController: scrollController,
      ),
    ),
  );
}
