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
                isGenerating ? Icons.auto_awesome : Icons.check_circle,
                color: Theme.of(context).colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isGenerating
                      ? 'Generating Lemmas'
                      : (isCancelled ? 'Generation Cancelled' : 'Generation Complete'),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (isGenerating && onCancel != null)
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
          if (isGenerating)
            Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: Text(
                'You\'ll be notified when ready.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
          if (totalConcepts != null && totalConcepts! > 0) ...[
            Text(
              isGenerating
                  ? '$conceptsProcessed of $totalConcepts cards done'
                  : (isCancelled
                      ? '$conceptsProcessed of $totalConcepts cards done'
                      : '$totalConcepts of $totalConcepts cards done'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: totalConcepts! > 0
                  ? (isGenerating
                      ? (currentConceptIndex + 1) / totalConcepts!
                      : (isCancelled ? conceptsProcessed / totalConcepts! : 1.0))
                  : 0,
              backgroundColor: Theme.of(context).colorScheme.surfaceVariant,
              valueColor: AlwaysStoppedAnimation<Color>(
                isGenerating
                    ? Theme.of(context).colorScheme.primary
                    : (isCancelled
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.primary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
