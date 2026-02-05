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
  final VoidCallback? onRefresh;

  const LeitnerDistributionCard({
    super.key,
    required this.distribution,
    required this.languages,
    required this.userId,
    this.onRefresh,
  });

  @override
  State<LeitnerDistributionCard> createState() => _LeitnerDistributionCardState();
}

class _LeitnerDistributionCardState extends State<LeitnerDistributionCard> {
  /// When true, show bins 1..max (including bin 10+ in gold). When false, only bins 1..9.
  bool _showGraduated = true;

  @override
  Widget build(BuildContext context) {
    final emoji = LanguageEmoji.getEmoji(widget.distribution.languageCode);
    
    // Derive max bin from distribution data (minimum 10 for empty state)
    final minBin = 1;
    final maxBinFromData = widget.distribution.distribution.isEmpty
        ? 10
        : widget.distribution.distribution.map((d) => d.bin).reduce((a, b) => a > b ? a : b);
    final maxBin = maxBinFromData < 10 ? 10 : maxBinFromData;
    final hasGraduatedBins = widget.distribution.distribution.any((d) => d.bin >= 10);
    final effectiveMaxBin = _showGraduated ? maxBin : (9.clamp(minBin, maxBin));
    
    // Create a map of bin -> LeitnerBinData for quick lookup
    final binDataMap = <int, LeitnerBinData>{};
    for (final binData in widget.distribution.distribution) {
      binDataMap[binData.bin] = binData;
    }
    
    // Create complete list of bins with counts (0 for missing bins), up to effectiveMaxBin
    final completeDistribution = <LeitnerBinData>[];
    for (int bin = minBin; bin <= effectiveMaxBin; bin++) {
      final existingBinData = binDataMap[bin];
      if (existingBinData != null) {
        completeDistribution.add(existingBinData);
      } else {
        completeDistribution.add(
          LeitnerBinData(
            bin: bin,
            count: 0,
            countDue: 0,
            countNotDue: 0,
          ),
        );
      }
    }
    
    // Find max count for scaling (only from actual data, not zeros)
    // Use the total count for each bin (should equal countDue + countNotDue)
    final maxCount = completeDistribution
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
                    'Leitner Bins',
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
                  icon: Icon(
                    Icons.refresh,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                  ),
                  onPressed: widget.onRefresh,
                  tooltip: 'Refresh chart data',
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
                        final binData = completeDistribution.firstWhere(
                          (d) => d.bin == binValue,
                          orElse: () => LeitnerBinData(bin: binValue, count: 0),
                        );
                        
                        final totalCount = binData.count;
                        final countNotDue = binData.countNotDue;
                        final countDue = binData.countDue;
                        
                        // Check if breakdown is available (if both are 0 but count > 0, breakdown isn't available)
                        final hasBreakdown = !(countNotDue == 0 && countDue == 0 && totalCount > 0);
                        
                        if (!hasBreakdown) {
                          // Fallback: show total count
                          return BarTooltipItem(
                            '$totalCount lemmas',
                            TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.bold,
                            ),
                          );
                        }
                        
                        // For stacked bars, show both segments in tooltip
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
                          // Show labels for all bins in range
                          final binValue = value.toInt();
                          if (binValue >= minBin && binValue <= maxBin) {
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
                  barGroups: completeDistribution.map((binData) {
                    const pastelDarkGreen = Color(0xFF6B8E5A);
                    const pastelDarkOrange = Color(0xFFF57C00);
                    const gold = Color(0xFFD4AF37); // Bin 10+ "not due"
                    
                    final numBins = completeDistribution.length;
                    final barWidth = (32.0 - numBins).clamp(8.0, 28.0);
                    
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
                    final notDueColor = binData.bin >= 10 ? gold : pastelDarkGreen;
                    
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

