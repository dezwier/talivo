import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/utils/language_emoji.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/card_generation_progress.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/card_generation_state.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Bottom drawer widget for generating lemmas for concepts with missing languages
class GenerateLemmasDrawer extends StatefulWidget {
  final CardGenerationState cardGenerationState;
  final Future<void> Function() onConfirmGenerate;
  final List<String> visibleLanguageCodes;
  /// Returns remaining cards left today (daily quota). Null while loading or on error.
  final Future<int?> Function() getRemainingToday;
  /// Returns preview: { cardCount: int, lemmasPerLanguage: Map<String, int> }. Null while loading or on error.
  final Future<Map<String, dynamic>?> Function() getConceptsToGeneratePreview;
  final ScrollController? scrollController;

  const GenerateLemmasDrawer({
    super.key,
    required this.cardGenerationState,
    required this.onConfirmGenerate,
    required this.visibleLanguageCodes,
    required this.getRemainingToday,
    required this.getConceptsToGeneratePreview,
    this.scrollController,
  });

  @override
  State<GenerateLemmasDrawer> createState() => _GenerateLemmasDrawerState();
}

class _GenerateLemmasDrawerState extends State<GenerateLemmasDrawer> {
  bool _isLoadingLemmas = false;
  int? _remainingToday;
  Map<String, dynamic>? _preview; // cardCount, lemmasPerLanguage

  @override
  void initState() {
    super.initState();
    _loadQuotaAndPreview();
  }

  Future<void> _loadQuotaAndPreview() async {
    final remaining = await widget.getRemainingToday();
    final preview = await widget.getConceptsToGeneratePreview();
    if (mounted) {
      setState(() {
        _remainingToday = remaining;
        _preview = preview;
      });
    }
  }

  int? get _costCards => _preview?['cardCount'] as int?;
  Map<String, int> get _lemmasPerLanguage =>
      Map<String, int>.from(_preview?['lemmasPerLanguage'] as Map? ?? {});

  @override
  Widget build(BuildContext context) {
    // Listen to state changes to update UI when progress changes
    return ListenableBuilder(
      listenable: widget.cardGenerationState,
      builder: (context, _) {
        final isGenerating = widget.cardGenerationState.isGeneratingCards;
        final hasProgress = widget.cardGenerationState.totalConcepts != null;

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
                  'Generate with AI',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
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
                  
                  // Progress widget (shown when generating or has progress)
                  if (hasProgress)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16.0),
                      child: CardGenerationProgressWidget(
                        totalConcepts: widget.cardGenerationState.totalConcepts,
                        currentConceptIndex: widget.cardGenerationState.currentConceptIndex,
                        currentConceptTerm: widget.cardGenerationState.currentConceptTerm,
                        currentConceptMissingLanguages: widget.cardGenerationState.currentConceptMissingLanguages,
                        conceptsProcessed: widget.cardGenerationState.conceptsProcessed,
                        cardsCreated: widget.cardGenerationState.cardsCreated,
                        errors: widget.cardGenerationState.errors,
                        sessionCostUsd: widget.cardGenerationState.sessionCostUsd,
                        isGenerating: widget.cardGenerationState.isGeneratingCards,
                        isCancelled: widget.cardGenerationState.isCancelled,
                        onCancel: widget.cardGenerationState.isGeneratingCards 
                            ? () => widget.cardGenerationState.handleCancel()
                            : null,
                        onDismiss: !widget.cardGenerationState.isGeneratingCards 
                            ? () {
                                widget.cardGenerationState.dismissProgress();
                                if (mounted) setState(() {});
                              }
                            : null,
                      ),
                    ),
                  
                  // Confirmation section (shown when not generating or when there's no progress)
                  if (!isGenerating && !hasProgress) ...[
                    // Quota and cost: inline text with small spinners when loading
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              _remainingToday != null
                                  ? 'You have $_remainingToday card${_remainingToday == 1 ? '' : 's'} left to create today.'
                                  : 'Checking quota…',
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (_remainingToday == null)
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              _preview != null
                                  ? 'This will use $_costCards card${_costCards == 1 ? '' : 's'} from your daily limit.'
                                  : 'Checking concepts…',
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (_preview == null)
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Grey box: cards affected + lemmas per language
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_preview != null) ...[
                            Text(
                              '$_costCards card${_costCards == 1 ? '' : 's'} affected.',
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 4.0),
                              child: Text(
                                'Only your own cards are included.',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                            if (_lemmasPerLanguage.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 12,
                                runSpacing: 4,
                                children: _lemmasPerLanguage.entries.map((e) {
                                  final flag = LanguageEmoji.getEmoji(e.key);
                                  return Text(
                                    '$flag ${e.key.toUpperCase()}: ${e.value}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  );
                                }).toList(),
                              ),
                            ],
                          ] else
                            Row(
                              children: [
                                Text(
                                  'Loading…',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    // Generate Lemmas button (disabled if over quota)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: (_isLoadingLemmas || widget.visibleLanguageCodes.isEmpty ||
                                _costCards == null || _remainingToday == null ||
                                _costCards! <= 0 || _remainingToday! < _costCards!)
                            ? null
                            : () async {
                                setState(() {
                                  _isLoadingLemmas = true;
                                });
                                
                                try {
                                  await widget.onConfirmGenerate();
                                  // Don't close drawer - let progress show
                                  if (mounted) {
                                    setState(() {
                                      _isLoadingLemmas = false;
                                    });
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    setState(() {
                                      _isLoadingLemmas = false;
                                    });
                                    AppSnackbar.showError(context, 'Error: ${e.toString()}');
                                  }
                                }
                              },
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _isLoadingLemmas
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Starting…',
                                    style: TextStyle(
                                      fontSize: AppTypography.scaleFontSize(16),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.auto_awesome),
                                  const SizedBox(width: 8),
                                  Text(
                                    _costCards != null && _costCards! > 0
                                        ? 'Generate ($_costCards card${_costCards == 1 ? '' : 's'})'
                                        : 'Generate Lemmas',
                                    style: TextStyle(
                                      fontSize: AppTypography.scaleFontSize(16),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    // Why button is disabled
                    if ((_costCards == null || _remainingToday == null ||
                            _costCards! <= 0 || _remainingToday! < _costCards!) &&
                        _preview != null &&
                        !_isLoadingLemmas)
                      Padding(
                        padding: const EdgeInsets.only(top: 12.0),
                        child: Text(
                          _costCards == null || _costCards! <= 0
                              ? 'Generate is disabled: no lemmas to generate for the current filters.'
                              : _remainingToday == null
                                  ? 'Generate is disabled: checking daily quota…'
                                  : 'Generate is disabled: you need $_costCards card${_costCards == 1 ? '' : 's'} but only have $_remainingToday left today.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                  ],
                  
                  // Bottom padding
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
      },
    );
  }
}

/// Helper function to show the generate lemmas bottom drawer
void showGenerateLemmasDrawer({
  required BuildContext context,
  required CardGenerationState cardGenerationState,
  required Future<void> Function() onConfirmGenerate,
  required List<String> visibleLanguageCodes,
  required Future<int?> Function() getRemainingToday,
  required Future<Map<String, dynamic>?> Function() getConceptsToGeneratePreview,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => GenerateLemmasDrawer(
        cardGenerationState: cardGenerationState,
        onConfirmGenerate: onConfirmGenerate,
        visibleLanguageCodes: visibleLanguageCodes,
        getRemainingToday: getRemainingToday,
        getConceptsToGeneratePreview: getConceptsToGeneratePreview,
        scrollController: scrollController,
      ),
    ),
  );
}

