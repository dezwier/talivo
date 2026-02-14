import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/utils/language_emoji.dart';

/// Widget displaying Leitner bin distribution as a bar chart.
/// Max bins shown are derived from distribution data (minimum 10). Bin 10+ use gold for "not due".
class LeitnerDistributionCard extends StatefulWidget {
  final LeitnerDistribution distribution;
  final List<Language> languages;
  final int userId;

  const LeitnerDistributionCard({
    super.key,
    required this.distribution,
    required this.languages,
    required this.userId,
  });

  @override
  State<LeitnerDistributionCard> createState() => _LeitnerDistributionCardState();
}

class _LeitnerDistributionCardState extends State<LeitnerDistributionCard> {
  /// When true, show bins 1..max (including bin 10+ in gold). When false, only bins 1..9.
  bool _showGraduated = true;
  final GlobalKey _infoButtonKey = GlobalKey();
  OverlayEntry? _infoTooltipEntry;

  /// Average bin for new (0), learning and graduated lemmas. New cards count as bin 0.
  static double? _averageBin(LeitnerDistribution d) {
    int totalCount = d.newConceptsCount;
    int weightedSum = 0;
    for (final binData in d.distribution) {
      totalCount += binData.count;
      weightedSum += binData.bin * binData.count;
    }
    if (totalCount == 0) return null;
    return weightedSum / totalCount;
  }

  /// Formats the "first next review" time. API returns the earliest next_review_at (any card).
  /// Only show "Now" when that time is in the past (cards are due). If <1 min in the future, show "in 1m" so it matches due count.
  static String _formatFirstNextReview(DateTime? date) {
    if (date == null) return 'No upcoming review';
    final now = DateTime.now();
    final difference = date.difference(now);
    if (difference.isNegative) return 'Now';
    if (difference.inMinutes == 0) return 'in 1m'; // <1 min away: not due yet, don't say "Now"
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

  void _showLeitnerInfoTooltip(BuildContext context) {
    if (_infoTooltipEntry != null) {
      _infoTooltipEntry!.remove();
      _infoTooltipEntry = null;
      return;
    }
    final firstReview = _formatFirstNextReview(widget.distribution.firstNextReviewAt);
    final avg = _averageBin(widget.distribution);
    final avgStr = avg == null ? '—' : avg.toStringAsFixed(3);
    final renderBox = _infoButtonKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;
    final position = renderBox.localToGlobal(Offset.zero);
    final buttonSize = renderBox.size;
    final theme = Theme.of(context);
    const double tooltipWidth = 130;
    const double tooltipHeight = 52;
    const double margin = 8;
    final screenSize = MediaQuery.sizeOf(context);
    // Above the button, and to the left (right edge of tooltip aligned with button's right edge; clamp so we stay on screen)
    final left = (position.dx + buttonSize.width - tooltipWidth).clamp(margin, screenSize.width - tooltipWidth - margin);
    final top = (position.dy - tooltipHeight - 4).clamp(margin, screenSize.height - tooltipHeight - margin);
    _infoTooltipEntry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _infoTooltipEntry?.remove();
              _infoTooltipEntry = null;
              setState(() {});
            },
          ),
          Positioned(
            left: left,
            top: top,
            child: Material(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: SizedBox(
                  width: tooltipWidth,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Next review: $firstReview',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Average bin: $avgStr',
                        style: theme.textTheme.bodySmall,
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
    Overlay.of(context).insert(_infoTooltipEntry!);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final emoji = LanguageEmoji.getEmoji(widget.distribution.languageCode);
    
    // Derive max bin from distribution data (minimum 10 for empty state)
    const minBin = 1;
    final maxBinFromData = widget.distribution.distribution.isEmpty
        ? 10
        : widget.distribution.distribution.map((d) => d.bin).reduce((a, b) => a > b ? a : b);
    final maxBin = maxBinFromData < 10 ? 10 : maxBinFromData;
    final hasGraduatedBins = widget.distribution.distribution.any((d) => d.bin >= 10 && d.count > 0);
    final effectiveMaxBin = _showGraduated ? maxBin : (9.clamp(minBin, maxBin));
    final newConceptsCount = widget.distribution.newConceptsCount;
    final showNewBar = newConceptsCount > 0;
    
    // Create a map of bin -> LeitnerBinData for quick lookup
    final binDataMap = <int, LeitnerBinData>{};
    for (final binData in widget.distribution.distribution) {
      binDataMap[binData.bin] = binData;
    }
    
    // Bins 1..effectiveMaxBin (with 0 for missing)
    final binsDistribution = <LeitnerBinData>[];
    for (int bin = minBin; bin <= effectiveMaxBin; bin++) {
      final existingBinData = binDataMap[bin];
      if (existingBinData != null) {
        binsDistribution.add(existingBinData);
      } else {
        binsDistribution.add(
          LeitnerBinData(
            bin: bin,
            count: 0,
            countDue: 0,
            countNotDue: 0,
          ),
        );
      }
    }
    
    // Chart data: optional "New" bar at x=0, then bins 1..effectiveMaxBin
    final chartDistribution = <LeitnerBinData>[
      if (showNewBar)
        LeitnerBinData(
          bin: 0,
          count: newConceptsCount,
          countDue: 0,
          countNotDue: 0,
        ),
      ...binsDistribution,
    ];
    
    // Max count for scaling (include new bar and bin data)
    final maxCount = chartDistribution
        .where((d) => d.count > 0)
        .map((d) => d.count)
        .fold(0, (a, b) => a > b ? a : b);

    return Container(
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
                  emoji,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Review Bins',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                if (hasGraduatedBins) ...[
                  Tooltip(
                    message: 'Graduated',
                    waitDuration: Duration.zero,
                    excludeFromSemantics: true,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          setState(() => _showGraduated = !_showGraduated);
                        },
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                          decoration: BoxDecoration(
                            color: _showGraduated
                                ? Theme.of(context).colorScheme.primaryContainer
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Icon(
                            Icons.school,
                            size: 15,
                            color: _showGraduated
                                ? Theme.of(context).colorScheme.onPrimaryContainer
                                : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                IconButton(
                  key: _infoButtonKey,
                  icon: Icon(
                    Icons.info_outline,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                  ),
                  onPressed: () => _showLeitnerInfoTooltip(context),
                  tooltip: 'Leitner info',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 200,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: maxCount > 0 ? maxCount * 1.1 : 10, // Add 10% padding
                  minY: 0,
                  groupsSpace: 4,
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => Theme.of(context).colorScheme.surface,
                      tooltipRoundedRadius: 8,
                      tooltipPadding: const EdgeInsets.all(8),
                      tooltipMargin: 8,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final binValue = group.x.toInt();
                        final binData = chartDistribution.firstWhere(
                          (d) => d.bin == binValue,
                          orElse: () => LeitnerBinData(bin: binValue, count: 0),
                        );
                        
                        final totalCount = binData.count;
                        if (binValue == 0) {
                          return BarTooltipItem(
                            'New: $totalCount concepts',
                            TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.bold,
                            ),
                          );
                        }
                        
                        final countNotDue = binData.countNotDue;
                        final countDue = binData.countDue;
                        final hasBreakdown = !(countNotDue == 0 && countDue == 0 && totalCount > 0);
                        
                        if (!hasBreakdown) {
                          return BarTooltipItem(
                            '$totalCount lemmas',
                            TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.bold,
                            ),
                          );
                        }
                        
                        return BarTooltipItem(
                          'Done: ${countNotDue}\nDue: ${countDue}\nTotal: $totalCount',
                          TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (value, meta) {
                          final binValue = value.toInt();
                          if (binValue == 0) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Text(
                                'New',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            );
                          }
                          if (binValue >= minBin && binValue <= effectiveMaxBin) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Text(
                                '$binValue',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                        reservedSize: 35,
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        getTitlesWidget: (value, meta) {
                          if (value == meta.min || value == meta.max) {
                            return const SizedBox.shrink();
                          }
                          return Text(
                            value.toInt().toString(),
                            style: Theme.of(context).textTheme.bodySmall,
                          );
                        },
                      ),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
                        strokeWidth: 1,
                      );
                    },
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border(
                      bottom: BorderSide(
                        color: Theme.of(context).colorScheme.outline.withOpacity(0.3),
                        width: 1,
                      ),
                      left: BorderSide(
                        color: Theme.of(context).colorScheme.outline.withOpacity(0.3),
                        width: 1,
                      ),
                    ),
                  ),
                  barGroups: chartDistribution.map((binData) {
                    const pastelDarkGreen = Color(0xFF6B8E5A);
                    const pastelDarkOrange = Color.fromARGB(255, 222, 222, 222);
                    const pastelBlue = Color.fromARGB(255, 86, 165, 197); // New (concepts with no user_lemma)
                    const gold = Color.fromARGB(255, 223, 175, 17); // Bin 10+ "not due"
                    
                    final numBins = chartDistribution.length;
                    final barWidth = (32.0 - numBins).clamp(8.0, 28.0);
                    
                    // New bar (bin 0): solid pastel blue
                    if (binData.bin == 0) {
                      final h = binData.count.toDouble();
                      return BarChartGroupData(
                        x: 0,
                        barRods: [
                          BarChartRodData(
                            toY: h,
                            fromY: 0,
                            width: barWidth,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                            rodStackItems: [
                              BarChartRodStackItem(0, h, pastelDarkGreen),
                            ],
                            borderSide: const BorderSide(color: pastelDarkGreen, width: 1),
                          ),
                        ],
                      );
                    }
                    
                    final totalCount = binData.count.toDouble();
                    final countNotDue = binData.countNotDue.toDouble();
                    final countDue = binData.countDue.toDouble();
                    final effectiveCountNotDue = (countNotDue == 0 && countDue == 0 && totalCount > 0)
                        ? totalCount
                        : countNotDue;
                    final effectiveCountDue = (countNotDue == 0 && countDue == 0 && totalCount > 0)
                        ? 0.0
                        : countDue;
                    
                    final rodStackItems = <BarChartRodStackItem>[];
                    final notDueColor = binData.bin >= 10 ?  gold: pastelBlue;
                    
                    if (effectiveCountNotDue > 0) {
                      rodStackItems.add(
                        BarChartRodStackItem(0, effectiveCountNotDue, notDueColor),
                      );
                    }
                    if (effectiveCountDue > 0) {
                      rodStackItems.add(
                        BarChartRodStackItem(
                          effectiveCountNotDue,
                          effectiveCountNotDue + effectiveCountDue,
                          pastelDarkOrange,
                        ),
                      );
                    }
                    
                    final barHeight = effectiveCountNotDue + effectiveCountDue;
                    return BarChartGroupData(
                      x: binData.bin,
                      barRods: [
                        BarChartRodData(
                          toY: barHeight,
                          fromY: 0,
                          width: barWidth,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                          rodStackItems: rodStackItems,
                          borderSide: BorderSide(color: notDueColor, width: 1),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

