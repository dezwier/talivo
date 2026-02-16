import 'package:flutter/material.dart';

import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CardGenerationProgressWidget extends StatelessWidget {
  final int? totalConcepts;
  final int currentConceptIndex;
  final String? currentConceptTerm;
  final List<String> currentConceptMissingLanguages;
  final int conceptsProcessed;
  final int cardsCreated;
  final List<String> errors;
  final double sessionCostUsd;
  final bool isGenerating;
  final bool isCancelled;
  final bool isCancelling;
  final VoidCallback? onCancel;
  final VoidCallback? onDismiss;

  const CardGenerationProgressWidget({
    super.key,
    required this.totalConcepts,
    required this.currentConceptIndex,
    required this.currentConceptTerm,
    required this.currentConceptMissingLanguages,
    required this.conceptsProcessed,
    required this.cardsCreated,
    required this.errors,
    required this.sessionCostUsd,
    required this.isGenerating,
    this.isCancelled = false,
    this.isCancelling = false,
    this.onCancel,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    if (totalConcepts == null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.5),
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
                (isGenerating || isCancelling) ? Icons.auto_awesome : Icons.check_circle,
                color: Theme.of(context).colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isCancelling
                          ? l10n.dictionaryCancelling
                          : (isGenerating
                              ? l10n.dictionaryGeneratingLemmas
                              : (isCancelled ? l10n.dictionaryGenerationCancelled : l10n.dictionaryGenerationComplete)),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (isCancelling)
                      Padding(
                        padding: const EdgeInsets.only(top: 2.0),
                        child: Text(
                          currentConceptTerm != null && currentConceptTerm!.isNotEmpty
                              ? l10n.dictionaryFinishingCurrentCard(currentConceptTerm!)
                              : l10n.dictionaryFinishingCurrentCardShort,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    else if (!isGenerating && currentConceptTerm != null && currentConceptTerm!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2.0),
                        child: Text(
                          l10n.dictionaryLastCard(currentConceptTerm!),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              if (isGenerating && !isCancelling && onCancel != null)
                TextButton.icon(
                  onPressed: onCancel,
                  icon: const Icon(Icons.cancel, size: 18),
                  label: Text(l10n.commonCancelButton),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                ),
              if (!isGenerating && onDismiss != null)
                IconButton(
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: l10n.dictionaryDismiss,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (isGenerating && !isCancelling)
            Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: Text(
                l10n.dictionaryNotifiedWhenReady,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
          if (isCancelling)
            Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: Text(
                l10n.dictionaryWaitingForCurrentCard,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
          if (totalConcepts != null && totalConcepts! > 0) ...[
            Text(
              (isGenerating || isCancelling)
                  ? l10n.dictionaryProcessingOf(
                      (conceptsProcessed + 1).clamp(1, totalConcepts!).toString(),
                      totalConcepts.toString(),
                    )
                  : (isCancelled
                      ? l10n.dictionaryCardsGeneratedOf(conceptsProcessed.toString(), totalConcepts.toString())
                      : l10n.dictionaryCardsGeneratedOf(totalConcepts.toString(), totalConcepts.toString())),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: totalConcepts! > 0
                  ? ((isGenerating || isCancelling)
                      ? (conceptsProcessed / totalConcepts!).clamp(0.0, 1.0)
                      : (isCancelled
                          ? conceptsProcessed / totalConcepts!
                          : 1.0))
                  : 0,
              backgroundColor: Theme.of(context).colorScheme.surfaceVariant,
              valueColor: AlwaysStoppedAnimation<Color>(
                Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
