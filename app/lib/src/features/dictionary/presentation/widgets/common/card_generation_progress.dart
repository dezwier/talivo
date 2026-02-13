import 'package:flutter/material.dart';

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
                          ? 'Cancelling…'
                          : (isGenerating
                              ? 'Generating Lemmas'
                              : (isCancelled ? 'Generation Cancelled' : 'Generation Complete')),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (isCancelling)
                      Padding(
                        padding: const EdgeInsets.only(top: 2.0),
                        child: Text(
                          currentConceptTerm != null && currentConceptTerm!.isNotEmpty
                              ? 'Finishing current card: $currentConceptTerm'
                              : 'Finishing current card…',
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
                          'Last card: $currentConceptTerm',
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
                  label: const Text('Cancel'),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                ),
              if (!isGenerating && onDismiss != null)
                IconButton(
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close, size: 20),
                  tooltip: 'Dismiss',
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
                'You\'ll be notified when ready.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
          if (isCancelling)
            Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: Text(
                'Waiting for the current card to finish, then generation will stop.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
          if (totalConcepts != null && totalConcepts! > 0) ...[
            Text(
              (isGenerating || isCancelling)
                  ? 'Processing ${(conceptsProcessed + 1).clamp(1, totalConcepts!)} of $totalConcepts'
                  : (isCancelled
                      ? '$conceptsProcessed of $totalConcepts cards generated'
                      : '$totalConcepts of $totalConcepts cards generated'),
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
