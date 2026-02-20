import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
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
  /// Called when user taps Cancel; typically calls cardGenerationState.handleCancel(currentUserId).
  final VoidCallback? onCancel;

  const GenerateLemmasDrawer({
    super.key,
    required this.cardGenerationState,
    required this.onConfirmGenerate,
    required this.visibleLanguageCodes,
    required this.getRemainingToday,
    required this.getConceptsToGeneratePreview,
    this.scrollController,
    this.onCancel,
  });

  @override
  State<GenerateLemmasDrawer> createState() => _GenerateLemmasDrawerState();
}

class _GenerateLemmasDrawerState extends State<GenerateLemmasDrawer> {
  bool _isLoadingLemmas = false;
  int? _remainingToday;
  Map<String, dynamic>? _preview; // cardCount, lemmasPerLanguage
  bool _wasGenerating = false;

  @override
  void initState() {
    super.initState();
    _loadQuotaAndPreview();
    _wasGenerating = widget.cardGenerationState.isGeneratingCards;
    widget.cardGenerationState.addListener(_onGenerationStateChanged);
  }

  @override
  void dispose() {
    widget.cardGenerationState.removeListener(_onGenerationStateChanged);
    super.dispose();
  }

  void _onGenerationStateChanged() {
    final isGenerating = widget.cardGenerationState.isGeneratingCards;
    if (_wasGenerating && !isGenerating && mounted) {
      _wasGenerating = false;
      _loadQuotaAndPreview();
    } else if (isGenerating && mounted) {
      _wasGenerating = true;
      _refetchRemainingOnly();
    }
  }

  Future<void> _refetchRemainingOnly() async {
    final remaining = await widget.getRemainingToday();
    if (mounted) {
      setState(() => _remainingToday = remaining);
    }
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

  /// Card count from preview (0 when none). Used for summary and button visibility.
  int get _impactCardCount {
    final v = _preview?['cardCount'];
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return 0;
  }

  Map<String, int> get _lemmasPerLanguage =>
      Map<String, int>.from(_preview?['lemmasPerLanguage'] as Map? ?? {});

  @override
  Widget build(BuildContext context) {
    // Listen to state changes to update UI when progress changes
    return ListenableBuilder(
      listenable: widget.cardGenerationState,
      builder: (context, _) {
        final hasProgress = widget.cardGenerationState.totalConcepts != null;
        // Remaining count: we refetch from server when generating so no client-side math.
        final remainingForDisplay = _remainingToday;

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
                  AppLocalizations.of(context)!.dictionaryGenerateWithAITitle,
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
                  
                  // Summary text (no card wrapper; stays visible when generating)
                  if (_preview != null) ...[
                    Text(
                      AppLocalizations.of(context)!.dictionaryGenerationRequestedForCards(_impactCardCount.toString()),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_lemmasPerLanguage.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: _lemmasPerLanguage.entries.map((e) {
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              LanguageFlagWidget(
                                languageCode: e.key,
                                size: 16,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${e.key.toUpperCase()}: ${e.value}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 3),
                    Padding(
                      padding: const EdgeInsets.only(top: 4.0),
                      child: Text(
                        AppLocalizations.of(context)!.dictionaryGenerateOnlyOwnCardsHint,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ] else
                    Row(
                      children: [
                        Text(
                          AppLocalizations.of(context)!.commonLoading,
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
                  if (_preview != null) ...[
                    // Generate Lemmas button (only when at least 1 card would be impacted)
                    if (_impactCardCount >= 1)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: (!hasProgress && !_isLoadingLemmas && widget.visibleLanguageCodes.isNotEmpty &&
                                  _remainingToday != null && _remainingToday! > 0)
                              ? () async {
                                  setState(() {
                                    _isLoadingLemmas = true;
                                  });
                                  try {
                                    await widget.onConfirmGenerate();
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
                                      AppSnackbar.showError(context, AppLocalizations.of(context)!.dictionaryGenerateError(e.toString()));
                                    }
                                  }
                                }
                              : null,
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
                                      AppLocalizations.of(context)!.dictionaryGenerateStarting,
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
                                      AppLocalizations.of(context)!.dictionaryGenerateLemmasButton,
                                      style: TextStyle(
                                        fontSize: AppTypography.scaleFontSize(16),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    // Progress / cancel info below the button
                    if (hasProgress) ...[
                      const SizedBox(height: 16),
                      CardGenerationProgressWidget(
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
                        isCancelling: widget.cardGenerationState.isCancelling,
                        onCancel: widget.cardGenerationState.isGeneratingCards && !widget.cardGenerationState.isCancelling
                            ? () {
                                if (widget.onCancel != null) {
                                  widget.onCancel!();
                                } else {
                                  widget.cardGenerationState.handleCancel(null);
                                }
                              }
                            : null,
                        onDismiss: !widget.cardGenerationState.isGeneratingCards
                            ? () {
                                widget.cardGenerationState.dismissProgress();
                                if (mounted) setState(() {});
                              }
                            : null,
                      ),
                    ],
                    // "Cards left" below the button (and below progress when visible)
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        if (remainingForDisplay == null && _remainingToday == null) ...[
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          remainingForDisplay != null
                              ? AppLocalizations.of(context)!.dictionaryCardsLeftForGenerationToday(remainingForDisplay.toString())
                              : AppLocalizations.of(context)!.commonCheckingQuota,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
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
  VoidCallback? onCancel,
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
        onCancel: onCancel,
      ),
    ),
  );
}

