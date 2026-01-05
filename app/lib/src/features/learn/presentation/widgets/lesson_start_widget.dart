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

/// Widget that displays the counts section as a funnel chart - rebuilds independently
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

  /// Calculate illustrative funnel widths using a combination of log scale and minimum widths
  /// This ensures all segments remain visible even when numbers shrink dramatically
  List<double> _calculateFunnelWidths() {
    final counts = [
      totalConceptsCount,
      filteredConceptsCount,
      conceptsWithBothLanguagesCount,
      conceptsWithoutCardsCount,
      cardCount,
    ];
    
    final maxCount = counts.reduce((a, b) => a > b ? a : b);
    if (maxCount == 0) {
      // All zeros - return equal widths
      return [1.0, 0.85, 0.70, 0.55, 0.30];
    }
    
    // Use illustrative approach: combine actual proportions with minimum widths
    // This creates a visually appealing funnel while keeping all segments visible
    final minProportion = 0.0; // Smallest segment is at least 25% of largest
    
    final widths = <double>[];
    for (int i = 0; i < counts.length; i++) {
      // Calculate base proportion from actual counts
      final actualProportion = counts[i] / maxCount;
      
      // Apply log-like compression: sqrt helps compress large differences
      final compressedProportion = actualProportion > 0 
          ? minProportion + (1.0 - minProportion) * (actualProportion * 0.5 + 0.5)
          : minProportion;
      
      // Create funnel effect: each segment narrower than previous
      // Start at 1.0 and reduce by ~15% per step, but ensure minimum
      final funnelStep = 1.0 - (i * 0.12);
      final finalProportion = (compressedProportion * 0.6 + funnelStep * 0.4)
          .clamp(minProportion, 1.0);
      
      widths.add(finalProportion);
    }
    
    // Normalize so the first is always 1.0
    final firstWidth = widths[0];
    return widths.map((w) => w / firstWidth).toList();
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
    
    final widths = _calculateFunnelWidths();
    final segmentHeight = 29.0;
    // Constrain max width to prevent full width bars on bigger screens
    // Account for card padding (16.0 on each side = 32.0 total)
    final screenWidth = MediaQuery.of(context).size.width;
    final cardPadding = 2.0; // 16.0 padding on each side
    final maxWidth = (screenWidth - cardPadding - 32.0).clamp(200.0, 400.0); // Max 400px to prevent card expansion
    final minSegmentWidth = 80.0; // Minimum width for smallest segment
    
    return SizedBox(
      width: maxWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < labels.length; i++)
            _buildFunnelSegment(
              context: context,
              label: labels[i],
              count: counts[i],
              topWidth: i == 0 ? maxWidth : maxWidth * widths[i - 1],
              bottomWidth: maxWidth * widths[i],
              height: segmentHeight,
              minWidth: minSegmentWidth,
              isHighlighted: i == labels.length - 1,
              colorScheme: colorScheme,
              theme: theme,
              containerWidth: maxWidth,
            ),
        ],
      ),
    );
  }

  Widget _buildFunnelSegment({
    required BuildContext context,
    required String label,
    required int count,
    required double topWidth,
    required double bottomWidth,
    required double height,
    required double minWidth,
    required bool isHighlighted,
    required ColorScheme colorScheme,
    required ThemeData theme,
    required double containerWidth,
  }) {
    // Ensure minimum width but keep symmetry - clamp both equally
    final effectiveTopWidth = (topWidth < minWidth) ? minWidth : topWidth;
    final effectiveBottomWidth = (bottomWidth < minWidth) ? minWidth : bottomWidth;
    
    return SizedBox(
      height: height,
      width: containerWidth,
      child: Stack(
        children: [
          // Funnel segment shape using CustomPaint - centered and symmetrical
          Positioned.fill(
            child: CustomPaint(
              painter: _FunnelSegmentPainter(
                topWidth: effectiveTopWidth,
                bottomWidth: effectiveBottomWidth,
                containerWidth: containerWidth,
                fillColor: isHighlighted
                    ? colorScheme.primaryContainer
                    : colorScheme.surface, // White in light theme
                borderColor: isHighlighted
                    ? colorScheme.primary.withValues(alpha: 0.5)
                    : colorScheme.outline.withValues(alpha: 0.2),
              ),
            ),
          ),
          // Label and count text - right-aligned labels with aligned hyphens
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 100.0, vertical: 5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Label - right-aligned
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.right,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isHighlighted
                          ? colorScheme.onPrimaryContainer
                          : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                      fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w500,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                // Hyphen separator - fixed width for alignment
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6.0),
                  child: Text(
                    '-',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isHighlighted
                          ? colorScheme.onPrimaryContainer
                          : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                      fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w500,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                // Count - left-aligned after hyphen
                Text(
                  count.toString(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isHighlighted
                        ? colorScheme.onPrimaryContainer
                        : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                    fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 13.5,
                  ),
                ),
                // Space from right edge
                const SizedBox(width: 8.0),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom painter for funnel segment trapezoids - ensures symmetrical narrowing with visible borders
class _FunnelSegmentPainter extends CustomPainter {
  final double topWidth;
  final double bottomWidth;
  final double containerWidth;
  final Color fillColor;
  final Color borderColor;

  _FunnelSegmentPainter({
    required this.topWidth,
    required this.bottomWidth,
    required this.containerWidth,
    required this.fillColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Calculate center point of the actual widget size
    // This ensures perfect symmetry - both sides narrow equally
    final centerX = size.width / 2;
    
    // Calculate left and right edges for top (perfectly centered)
    final topLeft = centerX - (topWidth / 2);
    final topRight = centerX + (topWidth / 2);
    
    // Calculate left and right edges for bottom (perfectly centered, narrower)
    // The narrowing happens equally on both sides
    final bottomLeft = centerX - (bottomWidth / 2);
    final bottomRight = centerX + (bottomWidth / 2);
    
    // Create perfectly symmetrical trapezoid path
    final path = Path()
      ..moveTo(topLeft, 0)
      ..lineTo(topRight, 0)
      ..lineTo(bottomRight, size.height)
      ..lineTo(bottomLeft, size.height)
      ..close();
    
    // Draw fill
    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);
    
    // Draw border on all sides
    final borderPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(path, borderPaint);
  }

  @override
  bool shouldRepaint(_FunnelSegmentPainter oldDelegate) {
    return topWidth != oldDelegate.topWidth ||
        bottomWidth != oldDelegate.bottomWidth ||
        containerWidth != oldDelegate.containerWidth ||
        fillColor != oldDelegate.fillColor ||
        borderColor != oldDelegate.borderColor;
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
    
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Padding(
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
                    Expanded(
                      child: Column(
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
                    ),
                    const SizedBox(width: 0),
                    // Number of cards section
                    Expanded(
                      child: Column(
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
                              ButtonSegment(value: 6, label: Text('6')),
                              ButtonSegment(value: 8, label: Text('8')),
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
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Funnel chart display wrapped in a card
            RepaintBoundary(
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
                      const SizedBox(height: 12.0),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Leitner distribution chart
            // Show when we have distribution data OR when logged out (to show empty bins)
            if (widget.leitnerDistribution != null)
              LeitnerDistributionCard(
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
            else if (widget.isLoadingLeitner)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16.0),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            // Start Lesson button - moved below Leitner chart
            SizedBox(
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
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start Lesson'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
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

