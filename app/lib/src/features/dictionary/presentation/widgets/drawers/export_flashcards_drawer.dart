import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/common_widgets/language_selection_widget.dart';
import 'package:archipelago/src/features/dictionary/data/flashcard_export_service.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Bottom drawer widget for exporting completed concepts as flashcards (A7 PDF).
class ExportFlashcardsDrawer extends StatefulWidget {
  final List<int> conceptIds;
  final int completedConceptsCount;
  final List<Language> availableLanguages;
  final List<String> visibleLanguageCodes;

  const ExportFlashcardsDrawer({
    super.key,
    required this.conceptIds,
    required this.completedConceptsCount,
    required this.availableLanguages,
    required this.visibleLanguageCodes,
  });

  @override
  State<ExportFlashcardsDrawer> createState() => _ExportFlashcardsDrawerState();
}

class _ExportFlashcardsDrawerState extends State<ExportFlashcardsDrawer> {
  List<String> _frontLanguageCodes = [];
  List<String> _backLanguageCodes = [];
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedFrontLanguages = prefs.getStringList('export_front_languages');
      final savedBackLanguages = prefs.getStringList('export_back_languages');

      if (savedFrontLanguages != null && savedFrontLanguages.isNotEmpty) {
        _frontLanguageCodes = savedFrontLanguages
            .where((code) => widget.visibleLanguageCodes.contains(code))
            .toList();
      }
      if (savedBackLanguages != null && savedBackLanguages.isNotEmpty) {
        _backLanguageCodes = savedBackLanguages
            .where((code) => widget.visibleLanguageCodes.contains(code))
            .toList();
      }

      if (_frontLanguageCodes.isEmpty && widget.visibleLanguageCodes.isNotEmpty) {
        _frontLanguageCodes = [widget.visibleLanguageCodes[0]];
      }
      if (_backLanguageCodes.isEmpty && widget.visibleLanguageCodes.isNotEmpty) {
        if (widget.visibleLanguageCodes.length > 1) {
          _backLanguageCodes = [widget.visibleLanguageCodes[1]];
        } else {
          _backLanguageCodes = [widget.visibleLanguageCodes[0]];
        }
      }

      if (mounted) setState(() {});
    } catch (e) {
      if (widget.visibleLanguageCodes.isNotEmpty) {
        _frontLanguageCodes = [widget.visibleLanguageCodes[0]];
        if (widget.visibleLanguageCodes.length > 1) {
          _backLanguageCodes = [widget.visibleLanguageCodes[1]];
        } else {
          _backLanguageCodes = [widget.visibleLanguageCodes[0]];
        }
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> _saveSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('export_front_languages', _frontLanguageCodes);
      await prefs.setStringList('export_back_languages', _backLanguageCodes);
    } catch (_) {}
  }

  List<Language> get _visibleLanguages {
    return widget.availableLanguages
        .where((lang) => widget.visibleLanguageCodes.contains(lang.code))
        .toList();
  }

  List<Language> get _frontAvailableLanguages => _visibleLanguages;
  List<Language> get _backAvailableLanguages => _visibleLanguages;

  void _onFrontLanguageChanged(List<String> selectedLanguages) {
    if (selectedLanguages.isEmpty) return;
    setState(() {
      _frontLanguageCodes = selectedLanguages;
      _saveSettings();
    });
  }

  void _onBackLanguageChanged(List<String> selectedLanguages) {
    if (selectedLanguages.isEmpty) return;
    setState(() {
      _backLanguageCodes = selectedLanguages;
      _saveSettings();
    });
  }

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
    if (_isExporting) return;

    setState(() => _isExporting = true);

    try {
      final result = await FlashcardExportService.exportFlashcardsPdf(
        conceptIds: widget.conceptIds,
        languagesFront: _frontLanguageCodes,
        languagesBack: _backLanguageCodes,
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
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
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
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0, bottom: 8.0),
                    child: Text(
                      '${widget.completedConceptsCount} ${widget.completedConceptsCount == 1 ? 'concept' : 'concepts'} will be exported as A7 cards',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.7),
                          ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Front (native language)',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 8),
                  LanguageSelectionWidget(
                    languages: _frontAvailableLanguages,
                    selectedLanguages: _frontLanguageCodes,
                    isLoading: false,
                    onSelectionChanged: _onFrontLanguageChanged,
                    itemsPerRow: 8,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Back (learning language)',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 8),
                  LanguageSelectionWidget(
                    languages: _backAvailableLanguages,
                    selectedLanguages: _backLanguageCodes,
                    isLoading: false,
                    onSelectionChanged: _onBackLanguageChanged,
                    itemsPerRow: 8,
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: (_frontLanguageCodes.isNotEmpty &&
                              _backLanguageCodes.isNotEmpty &&
                              !_isExporting)
                          ? _onExportPressed
                          : null,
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
                  SizedBox(
                      height: MediaQuery.of(context).padding.bottom + 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper function to show the export flashcards bottom drawer
void showExportFlashcardsDrawer({
  required BuildContext context,
  required List<int> conceptIds,
  required int completedConceptsCount,
  required List<Language> availableLanguages,
  required List<String> visibleLanguageCodes,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => ExportFlashcardsDrawer(
      conceptIds: conceptIds,
      completedConceptsCount: completedConceptsCount,
      availableLanguages: availableLanguages,
      visibleLanguageCodes: visibleLanguageCodes,
    ),
  );
}
