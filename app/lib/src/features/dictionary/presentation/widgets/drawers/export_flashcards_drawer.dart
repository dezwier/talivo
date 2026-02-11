import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/dictionary/data/flashcard_export_service.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Bottom drawer for confirming export of completed concepts as flashcards (A7).
/// Always uses native language on front, learning language on back.
class ExportFlashcardsDrawer extends StatefulWidget {
  final List<int> conceptIds;
  final int completedConceptsCount;
  /// User's native language code (front of cards).
  final String? nativeLanguageCode;
  /// User's learning language code (back of cards).
  final String? learningLanguageCode;

  final ScrollController? scrollController;

  const ExportFlashcardsDrawer({
    super.key,
    required this.conceptIds,
    required this.completedConceptsCount,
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
    if (widget.conceptIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No concepts to export'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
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
      final result = await FlashcardExportService.exportFlashcardsPdf(
        conceptIds: widget.conceptIds,
        languagesFront: [native],
        languagesBack: [learning],
      );

      if (!mounted) return;

      setState(() => _isExporting = false);

      if (result['success'] == true) {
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
        final content = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.completedConceptsCount} ${widget.completedConceptsCount == 1 ? 'concept' : 'concepts'} will be exported as A7 cards.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.9),
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Native language on front, learning language on back.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.7),
                      ),
                ),
                if (!canExport) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Set your native and learning language in Profile to export.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                  ),
                ],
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
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : Text(
                            'Export',
                            style: TextStyle(
                              fontSize: AppTypography.scaleFontSize(16),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
                SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
              ],
            ),
          ),
        ],
        );
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: widget.scrollController != null
              ? SingleChildScrollView(
                  controller: widget.scrollController,
                  child: content,
                )
              : content,
        );
      },
    );
  }
}

/// Helper function to show the export flashcards bottom drawer.
void showExportFlashcardsDrawer({
  required BuildContext context,
  required List<int> conceptIds,
  required int completedConceptsCount,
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
        conceptIds: conceptIds,
        completedConceptsCount: completedConceptsCount,
        nativeLanguageCode: nativeLanguageCode,
        learningLanguageCode: learningLanguageCode,
        scrollController: scrollController,
      ),
    ),
  );
}
