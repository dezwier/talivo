import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';

/// Widget that displays a start screen for the lesson
class LessonStartWidget extends StatefulWidget {
  final int cardCount;
  final int totalConceptsCount;
  final int filteredConceptsCount;
  final int conceptsWithBothLanguagesCount;
  final int conceptsWithoutCardsCount;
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
  final int? maxBins;
  final String? algorithm;
  final int? intervalStartHours;
  final double? intervalFactor;
  final VoidCallback? onConfigUpdated;

  const LessonStartWidget({
    super.key,
    required this.cardCount,
    required this.totalConceptsCount,
    required this.filteredConceptsCount,
    required this.conceptsWithBothLanguagesCount,
    required this.conceptsWithoutCardsCount,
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
    this.maxBins,
    this.algorithm,
    this.intervalStartHours,
    this.intervalFactor,
    this.onConfigUpdated,
  });

  @override
  State<LessonStartWidget> createState() => _LessonStartWidgetState();
}

/// Widget that displays the counts section as a text list - rebuilds independently
class _LessonCountsWidget extends StatelessWidget {
  final int cardCount;
  final int totalConceptsCount;
  final int filteredConceptsCount;
  final int conceptsWithBothLanguagesCount;
  final int conceptsWithoutCardsCount;
  final String cardMode; // 'new' or 'learned'

  const _LessonCountsWidget({
    required this.cardCount,
    required this.totalConceptsCount,
    required this.filteredConceptsCount,
    required this.conceptsWithBothLanguagesCount,
    required this.conceptsWithoutCardsCount,
    required this.cardMode,
  });

  String _getConceptsLabel() {
    if (cardMode == 'new') {
      return 'Cards new';
    } else if (cardMode == 'learned') {
      return 'Cards learned';
    } else {
      return 'Cards learned & new';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    final labels = [
      'Cards in dictionary',
      'Cards after filtering',
      'Cards with languages',
      _getConceptsLabel(),
      'Cards selected',
    ];
    
    final counts = [
      totalConceptsCount,
      filteredConceptsCount,
      conceptsWithBothLanguagesCount,
      conceptsWithoutCardsCount,
      cardCount,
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
              isHighlighted: i == labels.length - 1,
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
    required bool isHighlighted,
    required ColorScheme colorScheme,
    required ThemeData theme,
    required int labelWidth,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Label - fixed width for alignment
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isHighlighted
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
              fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w500,
              fontSize: 13.5,
            ),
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
            fontSize: 13.5,
          ),
          textAlign: TextAlign.right,
        ),
      ],
    );
  }
}

class _LessonStartWidgetState extends State<LessonStartWidget> {
  String _cardMode = 'new';
  int _localCardsToLearn = 4;

  @override
  void initState() {
    super.initState();
    _localCardsToLearn = widget.cardsToLearn;
    _cardMode = widget.cardMode;
    
    // Register callback to expose current settings
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onGetCurrentSettingsReady?.call(() {
        return {
          'cardsToLearn': _localCardsToLearn,
          'cardMode': _cardMode,
        };
      });
    });
  }

  @override
  void didUpdateWidget(LessonStartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cardsToLearn != oldWidget.cardsToLearn) {
      _localCardsToLearn = widget.cardsToLearn;
    }
    if (widget.cardMode != oldWidget.cardMode) {
      _cardMode = widget.cardMode;
    }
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
              ],
            ),
            const SizedBox(height: 16),
            // Learning Settings content (without card wrapper)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Filters, Mode, and Number of Cards side by side
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Filters section
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Filters',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 9),
                        if (widget.onFilterPressed != null)
                          _buildFilterChip(
                            context: context,
                            label: '',
                            isSelected: false,
                            onTap: widget.onFilterPressed!,
                            icon: Icons.filter_list,
                          ),
                      ],
                    ),
                    const SizedBox(width: 20),
                    // Mode selection section
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Mode',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'new', label: Text('New')),
                            ButtonSegment(value: 'learned', label: Text('Learned')),
                          ],
                          selected: <String>{_cardMode},
                          onSelectionChanged: (Set<String> newSelection) {
                            if (newSelection.isNotEmpty) {
                              final newMode = newSelection.first;
                              setState(() {
                                _cardMode = newMode;
                              });
                              // Update counters when mode changes
                              widget.onSettingsChanged?.call(_localCardsToLearn, newMode);
                            }
                          },
                          showSelectedIcon: false,
                          style: ButtonStyle(
                            shape: WidgetStateProperty.all<RoundedRectangleBorder>(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            padding: WidgetStateProperty.all<EdgeInsets>(
                              const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                            ),
                            minimumSize: WidgetStateProperty.all<Size>(
                              const Size(0, 32),
                            ),
                            textStyle: WidgetStateProperty.all<TextStyle>(
                              const TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    // Number of cards section - inline after mode
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cards',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(value: 2, label: Text('2')),
                            ButtonSegment(value: 4, label: Text('4')),
                          ],
                          selected: <int>{_localCardsToLearn},
                          onSelectionChanged: (Set<int> newSelection) {
                            if (newSelection.isNotEmpty) {
                              final newCount = newSelection.first;
                              setState(() {
                                _localCardsToLearn = newCount;
                              });
                              // Update counters when cards count changes
                              widget.onSettingsChanged?.call(newCount, _cardMode);
                            }
                          },
                          showSelectedIcon: false,
                          style: ButtonStyle(
                            shape: WidgetStateProperty.all<RoundedRectangleBorder>(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            padding: WidgetStateProperty.all<EdgeInsets>(
                              const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                            ),
                            minimumSize: WidgetStateProperty.all<Size>(
                              const Size(0, 32),
                            ),
                            textStyle: WidgetStateProperty.all<TextStyle>(
                              const TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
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
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8.0),
                            child: Text(
                              'Card Funnel',
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                          ),
                          // Funnel chart
                          _LessonCountsWidget(
                            cardCount: widget.cardCount,
                            totalConceptsCount: widget.totalConceptsCount,
                            filteredConceptsCount: widget.filteredConceptsCount,
                            conceptsWithBothLanguagesCount: widget.conceptsWithBothLanguagesCount,
                            conceptsWithoutCardsCount: widget.conceptsWithoutCardsCount,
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
                        userId: widget.userId ?? 0, // Use 0 as placeholder when logged out
                        onRefresh: widget.onRefreshLeitner,
                        maxBins: widget.maxBins ?? 7,
                        algorithm: widget.algorithm ?? 'fibonacci',
                        intervalStartHours: widget.intervalStartHours ?? 23,
                        intervalFactor: widget.intervalFactor,
                        onConfigUpdated: widget.onConfigUpdated,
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
                                      const SizedBox(width: 8),
                                      // Placeholder for info button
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
                                    _localCardsToLearn,
                                    _cardMode,
                                  );
                                }
                              : null,
                          icon: const Icon(
                            Icons.play_arrow,
                            size: 18,
                          ),
                          label: const Text(
                            'Start Lesson',
                            style: TextStyle(
                              fontSize: 14,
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
                                _localCardsToLearn,
                                _cardMode,
                              );
                            }
                          : null,
                      icon: const Icon(
                        Icons.play_arrow,
                        size: 24,
                      ),
                      label: const Text(
                        'Start Lesson',
                        style: TextStyle(
                          fontSize: 16,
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

