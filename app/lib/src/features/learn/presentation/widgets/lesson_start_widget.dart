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

  /// Learning = cards (after filtering) in bins 1–9, not graduated (bin 10+).
  static int _learningCount(LeitnerDistribution? distribution) {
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
    final learningCount = _learningCount(leitnerDistribution);
    final graduatedCount = _graduatedCount(leitnerDistribution);

    // Total = concepts after filter with both learning and native language (at bottom)
    // Row colors matching Leitner chart: New=green, Learning=blue, Graduated=gold, Due=orange
    const rowColors = [
      Color(0xFF6B8E5A), // New - pastel green
      Color.fromARGB(255, 95, 172, 202), // Learning - pastel blue
      Color.fromARGB(255, 243, 191, 19), // Graduated - gold
      Color.fromARGB(255, 222, 222, 222), // Due - orange
      null, // Total - no box
    ];
    final labels = [
      'New cards',
      'Learning cards',
      'Graduated cards',
      'Due for review',
      'Total',
    ];

    final counts = [
      newCount,
      learningCount,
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
  final _tutorialLeitnerKey = GlobalKey();
  final _tutorialCountersKey = GlobalKey();
  final _tutorialFiltersKey = GlobalKey();
  final _tutorialStartKey = GlobalKey();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;

  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startLearnTutorial() {
    _tutorialStep = 0;
    _showTutorialStep();
  }

  void _showTutorialStep() {
    _removeTutorialOverlay();
    final overlay = Overlay.of(context);
    final step = _tutorialStep;
    final messages = [
      'Ready to Learn\n\nThis is your Learning center. Cards are placed into bins based on how well you know them. Keep track here, and start your lessons and reviews.\n\nTap anywhere to continue.',
      'These are your learning bins.\n\nAs you learn and review cards, they move up to the next bin. Each next bin requires less frequent review. Move them all the way to bin 10 to graduate them 🎓',
      'These counters keep track of how many cards you have per learning status.',
      'Filter your cards to focus your learning on a particular topic or cards with a specific status.',
      'Review cards when cards are due for review, or start a lesson of new cards.',
    ];
    final keys = [_tutorialLeitnerKey, _tutorialCountersKey, _tutorialFiltersKey, _tutorialStartKey];
    final isIntroStep = step == 0;
    if (!isIntroStep && step > keys.length) return;
    final key = isIntroStep ? null : keys[step - 1];
    final message = messages[step];
    final isLast = step == messages.length - 1;

    _tutorialOverlayEntry = OverlayEntry(
      builder: (overlayContext) {
        final size = MediaQuery.sizeOf(overlayContext);
        Rect? highlightRect;
        double? tooltipTop;
        double? tooltipBottom;
        double? tooltipLeft;
        double? tooltipRight;
        if (isIntroStep) {
          tooltipTop = 48.0;
          tooltipLeft = 24.0;
          tooltipRight = 24.0;
        } else {
          final box = key!.currentContext?.findRenderObject() as RenderBox?;
          Rect? targetRect;
          if (box != null && box.hasSize) {
            targetRect = box.localToGlobal(Offset.zero) & box.size;
          }
          highlightRect = targetRect?.inflate(8);
          final effectiveHighlightRect = highlightRect ?? Rect.fromLTWH(24, 100, size.width - 48, 120);
          if (highlightRect != null) {
            const topMargin = 16.0;
            const bottomMargin = 24.0;
            const maxTooltipHeight = 320.0;
            final rect = effectiveHighlightRect;
            final bottomLimit = size.height - bottomMargin;
            final preferredBelow = rect.bottom + 12;
            if (preferredBelow + maxTooltipHeight <= bottomLimit) {
              tooltipTop = preferredBelow.clamp(topMargin, bottomLimit - maxTooltipHeight);
            } else if (rect.top - 12 - maxTooltipHeight >= topMargin) {
              tooltipBottom = size.height - (rect.top - 12);
            } else {
              tooltipTop = (rect.bottom - maxTooltipHeight).clamp(topMargin, bottomLimit - maxTooltipHeight);
            }
            tooltipLeft = effectiveHighlightRect.left.clamp(16.0, size.width - 280);
          }
        }
        final introParts = isIntroStep && message.contains('\n\n')
            ? message.split('\n\n')
            : null;
        return SizedBox.expand(
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (isLast) {
                      _removeTutorialOverlay();
                    } else {
                      setState(() {
                        _tutorialStep++;
                        _showTutorialStep();
                      });
                    }
                  },
                ),
              ),
              if (!isIntroStep && highlightRect != null)
                IgnorePointer(
                  child: CustomPaint(
                    size: size,
                    painter: _LearnTutorialBarrierPainter(
                      barrierColor: Theme.of(overlayContext).colorScheme.scrim.withValues(alpha: 0.3),
                      highlightRect: highlightRect!,
                      highlightRadius: 12,
                    ),
                  ),
                ),
              if (isIntroStep)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      color: Theme.of(overlayContext).colorScheme.scrim.withValues(alpha: 0.3),
                    ),
                  ),
                ),
              if (isIntroStep || tooltipTop != null || tooltipBottom != null)
                Positioned(
                  left: tooltipLeft ?? 16.0,
                  top: tooltipBottom == null ? tooltipTop : null,
                  bottom: tooltipBottom,
                  right: tooltipRight,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: tooltipRight != null ? size.width - 48 : 280),
                    child: Material(
                      elevation: 8,
                      borderRadius: BorderRadius.circular(12),
                      color: Theme.of(overlayContext).colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (introParts != null && introParts.length >= 2) ...[
                              Text(
                                introParts[0],
                                style: Theme.of(overlayContext).textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                introParts.sublist(1).join('\n\n'),
                                style: Theme.of(overlayContext).textTheme.bodyMedium,
                              ),
                            ] else
                              Text(
                                message,
                                style: Theme.of(overlayContext).textTheme.bodyMedium,
                              ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (step > 0)
                                  TextButton(
                                    onPressed: () {
                                      setState(() {
                                        _tutorialStep--;
                                        _showTutorialStep();
                                      });
                                    },
                                    child: const Text('Previous'),
                                  ),
                                if (step > 0) const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () {
                                    if (isLast) {
                                      _removeTutorialOverlay();
                                    } else {
                                      setState(() {
                                        _tutorialStep++;
                                        _showTutorialStep();
                                      });
                                    }
                                  },
                                  child: Text(isLast ? 'Done' : 'Next'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }

  /// Formats the "first next review" time for small print below the start button.
  static String _formatFirstNextReview(DateTime? date) {
    if (date == null) return 'No upcoming review';
    final now = DateTime.now();
    final difference = date.difference(now);
    if (difference.isNegative) return 'Now';
    if (difference.inMinutes == 0) return 'in 1m';
    if (difference.inDays == 0) {
      if (difference.inHours == 0) {
        return 'in ${difference.inMinutes}m';
      }
      final hours = difference.inHours;
      final minutes = difference.inMinutes.remainder(60);
      if (minutes == 0) return 'in ${hours}h';
      return 'in ${hours}h ${minutes}m';
    } else if (difference.inDays == 1) {
      return 'Tomorrow';
    } else if (difference.inDays < 7) {
      return 'in ${difference.inDays}d';
    } else if (difference.inDays < 30) {
      final weeks = (difference.inDays / 7).floor();
      return weeks == 1 ? 'in 1 week' : 'in $weeks weeks';
    } else if (difference.inDays < 365) {
      final months = (difference.inDays / 30).floor();
      return months == 1 ? 'in 1 month' : 'in $months months';
    } else {
      final years = (difference.inDays / 365).floor();
      return years == 1 ? 'in 1 year' : 'in $years years';
    }
  }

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
  void dispose() {
    _removeTutorialOverlay();
    super.dispose();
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
                const Spacer(),
                IconButton(
                  icon: Icon(
                    Icons.info_outline,
                    size: 20,
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                  onPressed: _startLearnTutorial,
                  style: IconButton.styleFrom(
                    padding: const EdgeInsets.all(4),
                    minimumSize: const Size(32, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  tooltip: 'How to use the Learn page',
                ),
              ],
            ),
            const SizedBox(height: 12),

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
                        child: RepaintBoundary(
                          key: _tutorialLeitnerKey,
                          child: leitnerCard,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: RepaintBoundary(
                          key: _tutorialCountersKey,
                          child: funnelCard,
                        ),
                      ),
                    ],
                  );
                } else {
                  // Small screen: funnel and leitner stacked
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RepaintBoundary(
                        key: _tutorialLeitnerKey,
                        child: leitnerCard,
                      ),
                      const SizedBox(height: 16),
                      RepaintBoundary(
                        key: _tutorialCountersKey,
                        child: funnelCard,
                      ),
                    ],
                  );
                }
              },
            ),
            const SizedBox(height: 16),
            // Filter button (left) and Start Lesson button (right), same height
            // On wide screens, constrain to same width as leitner chart above
            LayoutBuilder(
              builder: (context, constraints) {
                const buttonHeight = 48.0;
                final isWideScreen = constraints.maxWidth >= 1024;
                final startLessonButton = ElevatedButton.icon(
                  onPressed: (widget.onGenerateAndStartLesson != null && widget.cardCount > 0)
                      ? () async {
                          await widget.onGenerateAndStartLesson!(
                            10,
                            'auto', // Auto mode - will be handled by controller
                          );
                        }
                      : null,
                  icon: Icon(
                    Icons.play_arrow,
                    size: isWideScreen ? 18 : 24,
                  ),
                  label: Text(
                    widget.cardMode == 'new'
                        ? 'Start Lesson'
                        : 'Start Review',
                    style: TextStyle(
                      fontSize: AppTypography.scaleFontSize(isWideScreen ? 14 : 16),
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, buttonHeight),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                );
                final firstNextAt = widget.leitnerDistribution?.firstNextReviewAt;
                final showNextReview = firstNextAt != null &&
                    firstNextAt.isAfter(DateTime.now());
                final nextReviewText = showNextReview
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Center(
                          child: Text(
                            'Next review: ${_formatFirstNextReview(firstNextAt)}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      )
                    : null;
                final buttonRow = Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.onFilterPressed != null) ...[
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: RepaintBoundary(
                          key: _tutorialFiltersKey,
                          child: _buildFilterChip(
                            context: context,
                            label: '',
                            isSelected: false,
                            onTap: widget.onFilterPressed!,
                            icon: Icons.filter_list,
                            fixedHeight: buttonHeight,
                          ),
                        ),
                      ),
                    ],
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          RepaintBoundary(
                            key: _tutorialStartKey,
                            child: SizedBox(
                              width: double.infinity,
                              height: buttonHeight,
                              child: startLessonButton,
                            ),
                          ),
                          if (nextReviewText != null) nextReviewText,
                        ],
                      ),
                    ),
                  ],
                );
                if (isWideScreen) {
                  // Match leitner chart width: first column of side-by-side layout
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: buttonRow),
                      const SizedBox(width: 16),
                      const Expanded(child: SizedBox.shrink()),
                    ],
                  );
                }
                return buttonRow;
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
    double? fixedHeight,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    
    final child = icon != null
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
          );
    
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: fixedHeight,
        padding: EdgeInsets.symmetric(
          horizontal: icon != null ? 10 : 12,
          vertical: fixedHeight != null ? 0 : 8,
        ),
        alignment: fixedHeight != null ? Alignment.center : null,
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
        child: child,
      ),
    );
  }

}

class _LearnTutorialBarrierPainter extends CustomPainter {
  final Color barrierColor;
  final Rect highlightRect;
  final double highlightRadius;

  _LearnTutorialBarrierPainter({
    required this.barrierColor,
    required this.highlightRect,
    required this.highlightRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final highlightPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(highlightRect, Radius.circular(highlightRadius)),
      );
    final path = Path.combine(PathOperation.difference, fullPath, highlightPath);
    canvas.drawPath(path, Paint()..color = barrierColor);
  }

  @override
  bool shouldRepaint(covariant _LearnTutorialBarrierPainter oldDelegate) =>
      oldDelegate.highlightRect != highlightRect ||
      oldDelegate.barrierColor != barrierColor;
}

