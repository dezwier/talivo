import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Widget that displays a start screen for the lesson
class LessonStartWidget extends StatefulWidget {
  final int cardCount;
  final int totalConceptsCount;
  final int filteredConceptsCount;
  final int conceptsWithBothLanguagesCount;
  final int conceptsWithoutCardsCount;
  final int dueCardsCount;
  final int cardsToLearn;
  final String cardMode; // 'new' or 'learned'
  final ValueChanged<int>? onCardsToLearnChanged;
  final VoidCallback? onFilterPressed;
  final void Function(int cardsToLearn, String cardMode)? onSettingsChanged;
  final Future<void> Function(int cardsToLearn, String cardMode)? onGenerateAndStartLesson;
  final void Function(Map<String, dynamic> Function() getCurrentSettings)? onGetCurrentSettingsReady;
  final LeitnerDistribution? leitnerDistribution;
  final List<Language> languages;
  final int? userId;
  final VoidCallback? onRefreshLeitner;
  final bool isLoadingLeitner;
  final int? intervalStartHours;
  final VoidCallback? onConfigUpdated;

  const LessonStartWidget({
    super.key,
    required this.cardCount,
    required this.totalConceptsCount,
    required this.filteredConceptsCount,
    required this.conceptsWithBothLanguagesCount,
    required this.conceptsWithoutCardsCount,
    required this.dueCardsCount,
    required this.cardsToLearn,
    required this.cardMode,
    this.onCardsToLearnChanged,
    this.onFilterPressed,
    this.onSettingsChanged,
    this.onGenerateAndStartLesson,
    this.onGetCurrentSettingsReady,
    this.leitnerDistribution,
    this.languages = const [],
    this.userId,
    this.onRefreshLeitner,
    this.isLoadingLeitner = false,
    this.intervalStartHours,
    this.onConfigUpdated,
  });

  @override
  State<LessonStartWidget> createState() => _LessonStartWidgetState();
}

/// Widget that displays the counts section as a text list - rebuilds independently
class _LessonCountsWidget extends StatelessWidget {
  final int cardCount;
  final int conceptsWithBothLanguagesCount;
  final int dueCardsCount;
  final LeitnerDistribution? leitnerDistribution;
  final String cardMode; // 'new' or 'learned'

  const _LessonCountsWidget({
    required this.cardCount,
    required this.conceptsWithBothLanguagesCount,
    required this.dueCardsCount,
    this.leitnerDistribution,
    required this.cardMode,
  });

  /// New = concepts (after filtering) with no user_lemma for this user/language.
  /// Comes from API new_concepts_count (not from bin 0, which is user_lemmas not yet in a bin).
  static int _newCount(LeitnerDistribution? distribution) {
    if (distribution == null) return 0;
    return distribution.newConceptsCount;
  }

  /// Practiced = cards (after filtering) in bins 1–9, not graduated (bin 10+).
  static int _practicedCount(LeitnerDistribution? distribution) {
    if (distribution == null) return 0;
    return distribution.distribution
        .where((d) => d.bin >= 1 && d.bin < 10)
        .fold<int>(0, (sum, d) => sum + d.count);
  }

  static int _graduatedCount(LeitnerDistribution? distribution) {
    if (distribution == null) return 0;
    return distribution.distribution
        .where((d) => d.bin >= 10)
        .fold<int>(0, (sum, d) => sum + d.count);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final newCount = _newCount(leitnerDistribution);
    final practicedCount = _practicedCount(leitnerDistribution);
    final graduatedCount = _graduatedCount(leitnerDistribution);

    // Total = concepts after filter with both learning and native language (at bottom)
    // Row colors matching Leitner chart: New=green, Practiced=blue, Graduated=gold, Due=orange
    const rowColors = [
      Color(0xFF6B8E5A), // New - pastel green
      Color.fromARGB(255, 95, 172, 202), // Practiced - pastel blue
      Color.fromARGB(255, 243, 191, 19), // Graduated - gold
      Color.fromARGB(255, 222, 222, 222), // Due - orange
      null, // Total - no box
    ];
    final labels = [
      'New cards',
      'Practiced cards',
      'Graduated cards',
      'Due for review',
      'Total',
    ];

    final counts = [
      newCount,
      practicedCount,
      graduatedCount,
      dueCardsCount,
      conceptsWithBothLanguagesCount,
    ];
    
    // Find the longest label to align all numbers
    final longestLabelLength = labels.map((l) => l.length).reduce((a, b) => a > b ? a : b);
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < labels.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i < labels.length - 1 ? 8.0 : 0),
            child: _buildTextRow(
              context: context,
              label: labels[i],
              count: counts[i],
              rowColor: rowColors[i],
              isHighlighted: false,
              colorScheme: colorScheme,
              theme: theme,
              labelWidth: longestLabelLength,
            ),
          ),
      ],
    );
  }

  Widget _buildTextRow({
    required BuildContext context,
    required String label,
    required int count,
    Color? rowColor,
    required bool isHighlighted,
    required ColorScheme colorScheme,
    required ThemeData theme,
    required int labelWidth,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Optional colored box + label
        Expanded(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (rowColor != null) ...[
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: rowColor,
                    borderRadius: BorderRadius.circular(2),
                    border: Border.all(
                      color: rowColor.withValues(alpha: 0.8),
                      width: 0.5,
                    ),
                  ),
                ),
              ],
              Flexible(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isHighlighted
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                    fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w500,
                    fontSize: AppTypography.scaleFontSize(13.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Count - right-aligned
        Text(
          count.toString(),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: isHighlighted
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w500,
            fontSize: AppTypography.scaleFontSize(13.5),
          ),
          textAlign: TextAlign.right,
        ),
      ],
    );
  }
}

class _LessonStartWidgetState extends State<LessonStartWidget> {
  @override
  void initState() {
    super.initState();
    
    // Register callback to expose current settings
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onGetCurrentSettingsReady?.call(() {
        return {
          'cardsToLearn': 10,
          'cardMode': 'auto', // Auto mode - will be handled by controller
        };
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.school_outlined,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Ready to Learn',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (widget.onFilterPressed != null) ...[
                  const Spacer(),
                  _buildFilterChip(
                    context: context,
                    label: '',
                    isSelected: false,
                    onTap: widget.onFilterPressed!,
                    icon: Icons.filter_list,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),

            // Responsive layout for funnel and leitner
            Builder(
              builder: (context) {
                final screenWidth = MediaQuery.of(context).size.width;
                final isWideScreen = screenWidth >= 1024;
                
                // Funnel chart display wrapped in a card
                final funnelCard = RepaintBoundary(
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.symmetric(horizontal: 0.0),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                        width: 1.0,
                        style: BorderStyle.solid,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Title row
                          const SizedBox(height: 6.0),
                          // Funnel chart
                          _LessonCountsWidget(
                            cardCount: widget.cardCount,
                            conceptsWithBothLanguagesCount: widget.conceptsWithBothLanguagesCount,
                            dueCardsCount: widget.dueCardsCount,
                            leitnerDistribution: widget.leitnerDistribution,
                            cardMode: widget.cardMode,
                          ),
                          // Whitespace below funnel within card
                          const SizedBox(height: 6.0),
                        ],
                      ),
                    ),
                  ),
                );

                // Leitner distribution chart
                final leitnerCard = widget.leitnerDistribution != null
                    ? LeitnerDistributionCard(
                        distribution: widget.leitnerDistribution!,
                        languages: widget.languages,
                        userId: widget.userId ?? 0,
                        onRefresh: widget.onRefreshLeitner,
                      )
                    : widget.isLoadingLeitner
                        ? Container(
                            margin: const EdgeInsets.symmetric(horizontal: 0.0),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                                width: 1,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        '📚',
                                        style: Theme.of(context).textTheme.titleSmall,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Leitner Bins',
                                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                      ),
                                      // Placeholder for refresh button
                                      SizedBox(
                                        width: 18,
                                        height: 18,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  // Empty chart area with same height as actual chart
                                  SizedBox(
                                    height: 200,
                                    child: Center(
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : const SizedBox.shrink();

                if (isWideScreen) {
                  // Wide screen: funnel and leitner side by side
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: leitnerCard,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: funnelCard,
                      ),
                    ],
                  );
                } else {
                  // Small screen: funnel and leitner stacked
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      leitnerCard,
                      const SizedBox(height: 16),
                      funnelCard,
                    ],
                  );
                }
              },
            ),
            const SizedBox(height: 16),
            // Start Lesson button - moved below Leitner chart
            LayoutBuilder(
              builder: (context, constraints) {
                final isWideScreen = constraints.maxWidth >= 1024;
                if (isWideScreen) {
                  // Match the width of one card (half width minus gap)
                  return Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: (widget.onGenerateAndStartLesson != null && widget.cardCount > 0)
                              ? () async {
                                  await widget.onGenerateAndStartLesson!(
                                    10,
                                    'auto', // Auto mode - will be handled by controller
                                  );
                                }
                              : null,
                          icon: const Icon(
                            Icons.play_arrow,
                            size: 18,
                          ),
                          label: Text(
                            widget.cardMode == 'new'
                                ? 'Start Lesson'
                                : 'Start Review',
                            style: TextStyle(
                              fontSize: AppTypography.scaleFontSize(14),
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      const Expanded(child: SizedBox()),
                    ],
                  );
                } else {
                  return SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: (widget.onGenerateAndStartLesson != null && widget.cardCount > 0)
                          ? () async {
                              await widget.onGenerateAndStartLesson!(
                                10,
                                'auto', // Auto mode - will be handled by controller
                              );
                            }
                          : null,
                      icon: const Icon(
                        Icons.play_arrow,
                        size: 24,
                      ),
                      label: Text(
                        widget.cardMode == 'new'
                            ? 'Start Lesson'
                            : 'Start Review',
                        style: TextStyle(
                          fontSize: AppTypography.scaleFontSize(16),
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  );
                }
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
  }

  Widget _buildFilterChip({
    required BuildContext context,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: icon != null ? 10 : 12,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? colorScheme.primary
                : colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: icon != null
            ? Icon(
                icon,
                size: 20,
                color: isSelected
                    ? colorScheme.onPrimaryContainer
                    : colorScheme.onSurface,
              )
            : Text(
                label,
                style: TextStyle(
                  color: isSelected
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurface,
                ),
              ),
      ),
    );
  }

}

