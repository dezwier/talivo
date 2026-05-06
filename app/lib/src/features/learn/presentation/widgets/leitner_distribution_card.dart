import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

/// Widget displaying Leitner bin distribution as a bar chart.
/// Max bins shown are derived from distribution data (minimum 10). Bin 10+ use gold for "not due".
class LeitnerDistributionCard extends StatefulWidget {
  final LeitnerDistribution distribution;
  final int userId;
  final VoidCallback? onFilterPressed;
  /// For tutorial overlay targeting (e.g. filter control).
  final Key? filterKey;

  const LeitnerDistributionCard({
    super.key,
    required this.distribution,
    required this.userId,
    this.onFilterPressed,
    this.filterKey,
  });

  @override
  State<LeitnerDistributionCard> createState() => _LeitnerDistributionCardState();
}

class _LeitnerDistributionCardState extends State<LeitnerDistributionCard> {
  /// When false, show full range (New through 10 or max). When true, zoom to learning only (bins 1..9).
  bool _zoomToLearning = false;

  @override
  Widget build(BuildContext context) {
    final newConceptsCount = widget.distribution.newConceptsCount;
    final hasGraduatedBins = widget.distribution.distribution.any((d) => d.bin >= 10 && d.count > 0);
    final hasLearningBins = widget.distribution.distribution.any(
      (d) => d.bin >= 1 && d.bin <= 9 && d.count > 0,
    );
    final canShowZoomToggle = hasGraduatedBins || hasLearningBins;

    // Always show New (0) to 10 bins; if user has higher bins, show New to max. When zoomed: bins 1..9 only.
    final maxBinFromData = widget.distribution.distribution.isEmpty
        ? 10
        : widget.distribution.distribution.map((d) => d.bin).reduce((a, b) => a > b ? a : b);
    const defaultMaxBin = 10;
    final fullRangeMaxBin = maxBinFromData < defaultMaxBin ? defaultMaxBin : maxBinFromData;

    final int effectiveMinBin;
    final int effectiveMaxBin;
    final bool showNewBar;
    if (_zoomToLearning) {
      effectiveMinBin = 1;
      effectiveMaxBin = 9;
      showNewBar = false;
    } else {
      effectiveMinBin = 0;
      effectiveMaxBin = fullRangeMaxBin;
      showNewBar = true; // Always show New (0) slot when showing full range
    }

    // Create a map of bin -> LeitnerBinData for quick lookup
    final binDataMap = <int, LeitnerBinData>{};
    for (final binData in widget.distribution.distribution) {
      binDataMap[binData.bin] = binData;
    }

    // Bins effectiveMinBin..effectiveMaxBin (with placeholders for missing). When showing New bar, start at 1 to avoid duplicating bin 0.
    final binsDistribution = <LeitnerBinData>[];
    final rangeStart = showNewBar ? 1 : effectiveMinBin;
    for (int bin = rangeStart; bin <= effectiveMaxBin; bin++) {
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

    // Chart data: optional "New" bar at x=0 when not zoomed, then bins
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
    final chartMaxY = maxCount > 0 ? maxCount * 1.2 : 10.0;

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
        padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 4.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8.0),
              child: SizedBox(
                height: 200,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: chartMaxY, // Add headroom for subtle count labels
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
                          if (binValue >= effectiveMinBin && binValue <= effectiveMaxBin) {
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
                        showTitles: false,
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
                    show: false,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
                        strokeWidth: 1,
                      );
                    },
                  ),
                  borderData: FlBorderData(
                    show: false,
                  ),
                  barGroups: chartDistribution.map((binData) {
                    const pastelDarkGreen = Color(0xFF6B8E5A);
                    const pastelDarkOrange = Color.fromARGB(255, 222, 222, 222);
                    const pastelBlue = Color.fromARGB(255, 86, 165, 197); // New (concepts with no user_lemma_script row)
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
                    IgnorePointer(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          if (chartDistribution.isEmpty) return const SizedBox.shrink();

                        const bottomTitlesReservedHeight = 35.0;
                        const labelYOffset = 16.0;
                        final chartWidth = constraints.maxWidth;
                        final drawableHeight = (constraints.maxHeight - bottomTitlesReservedHeight).clamp(0.0, constraints.maxHeight);
                        final slotWidth = chartWidth / chartDistribution.length;

                          return Stack(
                            children: [
                              for (int index = 0; index < chartDistribution.length; index++)
                                if (chartDistribution[index].count > 0) ...[
                                  Builder(
                                    builder: (context) {
                                      final bin = chartDistribution[index];
                                      final totalCount = bin.count.toDouble();
                                      final countNotDue = bin.countNotDue.toDouble();
                                      final countDue = bin.countDue.toDouble();
                                      final effectiveCountNotDue = (countNotDue == 0 && countDue == 0 && totalCount > 0)
                                          ? totalCount
                                          : countNotDue;
                                      final effectiveCountDue = (countNotDue == 0 && countDue == 0 && totalCount > 0)
                                          ? 0.0
                                          : countDue;
                                      final barHeight = effectiveCountNotDue + effectiveCountDue;

                                      final xCenter = (slotWidth * index) + (slotWidth / 2);
                                      final top = (drawableHeight - ((barHeight / chartMaxY) * drawableHeight) - labelYOffset)
                                          .clamp(0.0, constraints.maxHeight - 14);

                                      return Positioned(
                                        left: (xCenter - (slotWidth / 2)).clamp(0.0, chartWidth - slotWidth),
                                        top: top,
                                        width: slotWidth,
                                        child: Center(
                                          child: Text(
                                            '${bin.count}',
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurface
                                                      .withValues(alpha: 0.28),
                                                  fontWeight: FontWeight.w500,
                                                ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                            ],
                          );
                        },
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 0,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.onFilterPressed != null) ...[
                            Tooltip(
                              message: AppLocalizations.of(context)!.filterFiltersTitle,
                              waitDuration: Duration.zero,
                              excludeFromSemantics: true,
                              child: Material(
                                key: widget.filterKey,
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: widget.onFilterPressed,
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Icon(
                                      Icons.filter_list,
                                      size: 15,
                                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (canShowZoomToggle) const SizedBox(width: 2),
                          ],
                          if (canShowZoomToggle)
                            Tooltip(
                              message: _zoomToLearning
                                  ? AppLocalizations.of(context)!.learnShowAllBins
                                  : AppLocalizations.of(context)!.learnZoomToLearningBins,
                              waitDuration: Duration.zero,
                              excludeFromSemantics: true,
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () {
                                    setState(() => _zoomToLearning = !_zoomToLearning);
                                  },
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: _zoomToLearning
                                          ? Theme.of(context).colorScheme.primaryContainer
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Icon(
                                      Icons.zoom_in_map,
                                      size: 15,
                                      color: _zoomToLearning
                                          ? Theme.of(context).colorScheme.onPrimaryContainer
                                          : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

