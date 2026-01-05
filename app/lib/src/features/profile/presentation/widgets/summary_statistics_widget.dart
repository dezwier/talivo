import 'package:flutter/material.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/utils/language_emoji.dart';

class SummaryStatisticsWidget extends StatelessWidget {
  final SummaryStats? summaryStats;
  final String? learningLanguage;

  const SummaryStatisticsWidget({
    super.key,
    this.summaryStats,
    this.learningLanguage,
  });

  /// Format number with compact notation (e.g., 1.2k for 1200+)
  String _formatCompactNumber(int value) {
    if (value >= 1000) {
      final thousands = value / 1000;
      if (thousands % 1 == 0) {
        return '${thousands.toInt()}k';
      } else {
        return '${thousands.toStringAsFixed(1)}k';
      }
    }
    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    // If stats is null or empty, show 0s for learning language if available
    if (summaryStats == null || summaryStats!.languageStats.isEmpty) {
      if (learningLanguage != null && learningLanguage!.isNotEmpty) {
        final emoji = LanguageEmoji.getEmoji(learningLanguage!);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 0.0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 0, bottom: 12),
                        child: Text(
                          emoji,
                          style: Theme.of(context).textTheme.displaySmall,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: _buildInlineStatItem(
                      context: context,
                      value: '0',
                      label: 'Lemmas',
                    ),
                  ),
                  Expanded(
                    child: _buildInlineStatItem(
                      context: context,
                      value: '0',
                      label: 'Words',
                    ),
                  ),
                  Expanded(
                    child: _buildInlineStatItem(
                      context: context,
                      value: '0',
                      label: 'Lessons',
                    ),
                  ),
                  Expanded(
                    child: _buildInlineStatItem(
                      context: context,
                      value: '0',
                      label: 'Exercises',
                    ),
                  ),
                  Expanded(
                    child: _buildInlineStatItem(
                      context: context,
                      value: '0',
                      label: 'Minutes',
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      }
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...summaryStats!.languageStats.asMap().entries.map((entry) {
          final index = entry.key;
          final stat = entry.value;
          final isLast = index == summaryStats!.languageStats.length - 1;
          final emoji = LanguageEmoji.getEmoji(stat.languageCode);
          final minutes = (stat.totalTimeSeconds / 60).round();
          final timeValue = minutes >= 60 
              ? '${(minutes / 60).round()}'
              : minutes.toString();
          final timeLabel = minutes >= 60 ? 'Hours' : 'Minutes';
          
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 0.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 0, bottom: 12),
                          child: Text(
                            emoji,
                            style: Theme.of(context).textTheme.displaySmall,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: _buildInlineStatItem(
                        context: context,
                        value: _formatCompactNumber(stat.lemmaCount),
                        label: 'Lemmas',
                      ),
                    ),
                    Expanded(
                      child: _buildInlineStatItem(
                        context: context,
                        value: _formatCompactNumber(stat.uniqueWordsCount),
                        label: 'Words',
                      ),
                    ),
                    Expanded(
                      child: _buildInlineStatItem(
                        context: context,
                        value: _formatCompactNumber(stat.lessonCount),
                        label: 'Lessons',
                      ),
                    ),
                    Expanded(
                      child: _buildInlineStatItem(
                        context: context,
                        value: _formatCompactNumber(stat.exerciseCount),
                        label: 'Exercises',
                      ),
                    ),
                    Expanded(
                      child: _buildInlineStatItem(
                        context: context,
                        value: timeValue,
                        label: timeLabel,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isLast)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: Theme.of(context).colorScheme.outline.withOpacity(0.1),
                  ),
                ),
            ],
          );
        }).toList(),
      ],
    );
  }

  Widget _buildInlineStatItem({
    required BuildContext context,
    required String value,
    required String label,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
        ),
      ],
    );
  }
}

