import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:intl/intl.dart';

/// Widget displaying practice time per language per day (bar chart).
class ExercisesDailyChartCard extends StatefulWidget {
  final PracticeDaily? practiceDaily;
  final List<Language> languages;
  final double? horizontalMargin;

  const ExercisesDailyChartCard({
    super.key,
    this.practiceDaily,
    required this.languages,
    this.horizontalMargin,
  });

  @override
  State<ExercisesDailyChartCard> createState() => _ExercisesDailyChartCardState();
}

class _ExercisesDailyChartCardState extends State<ExercisesDailyChartCard> {
  String _getLanguageName(String code) {
    // Single aggregate series for Cards Made
    if (code == 'total') return 'Cards Made';
    final language = widget.languages.firstWhere(
      (lang) => lang.code == code,
      orElse: () => Language(code: code, name: code.toUpperCase()),
    );
    return language.name;
  }

  /// Pastel dark green used for Created/cards_made and in other profile charts.
  static const Color _pastelDarkGreen = Color(0xFF6B8E5A);

  Color _getLanguageColor(String languageCode) {
    switch (languageCode.toLowerCase()) {
      case 'total':
        // Cards Made / Created: same green as in other charts (calendar, leitner)
        return _pastelDarkGreen;
      case 'it':
        // Italian pastel dark green
        return const Color(0xFF6B8E5A);
      case 'fr':
        // French dark pastel blue
        return const Color(0xFF5A7A9A);
      default:
        // Default colors for other languages
        return Theme.of(context).colorScheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Collect all unique dates and sort them
    final allDates = <String>{};
    if (widget.practiceDaily != null && widget.practiceDaily!.languageData.isNotEmpty) {
      for (final langData in widget.practiceDaily!.languageData) {
        for (final dailyData in langData.dailyData) {
          allDates.add(dailyData.date);
        }
      }
    }
    List<String> sortedDates = allDates.toList()..sort();
    
    // Fill in every day in the range so days with 0 value are shown
    if (sortedDates.isNotEmpty) {
      final minDate = DateTime.parse(sortedDates.first);
      final maxDate = DateTime.parse(sortedDates.last);
      final fullRange = <String>[];
      for (var d = DateTime(minDate.year, minDate.month, minDate.day);
          !d.isAfter(DateTime(maxDate.year, maxDate.month, maxDate.day));
          d = d.add(const Duration(days: 1))) {
        fullRange.add(d.toIso8601String().split('T')[0]);
      }
      sortedDates = fullRange;
    }
    
    // If no data, create empty chart with default date range (last 7 days)
    final bool isEmpty = widget.practiceDaily == null || 
                        widget.practiceDaily!.languageData.isEmpty || 
                        sortedDates.isEmpty;
    
    if (isEmpty) {
      // Generate default dates for empty chart (last 7 days)
      final now = DateTime.now();
      sortedDates.clear();
      for (int i = 6; i >= 0; i--) {
        final date = now.subtract(Duration(days: i));
        sortedDates.add(date.toIso8601String().split('T')[0]);
      }
    }

    // Chart only: show last 30 days (data unchanged)
    const int chartDays = 42;
    final List<String> chartDates = sortedDates.length > chartDays
        ? sortedDates.sublist(sortedDates.length - chartDays)
        : List<String>.from(sortedDates);

    // Create a map of language code to color
    final languageColorMap = <String, Color>{};
    final defaultColors = [
      Theme.of(context).colorScheme.primary,
      Theme.of(context).colorScheme.secondary,
      Theme.of(context).colorScheme.tertiary,
      Colors.orange,
      Colors.purple,
      Colors.teal,
      Colors.pink,
      Colors.amber,
    ];
    
    int defaultColorIndex = 0;
    if (!isEmpty && widget.practiceDaily != null) {
      for (final langData in widget.practiceDaily!.languageData) {
        if (!languageColorMap.containsKey(langData.languageCode)) {
          // Use specific colors for total (Created), Italian and French, otherwise default
          if (langData.languageCode.toLowerCase() == 'total' ||
              langData.languageCode.toLowerCase() == 'it' || 
              langData.languageCode.toLowerCase() == 'fr') {
            languageColorMap[langData.languageCode] = _getLanguageColor(langData.languageCode);
          } else {
            languageColorMap[langData.languageCode] = defaultColors[defaultColorIndex % defaultColors.length];
            defaultColorIndex++;
          }
        }
      }
    }

    // Build date -> count maps for each language
    final languageDateCountMaps = <String, Map<String, int>>{};
    if (!isEmpty && widget.practiceDaily != null) {
      for (final langData in widget.practiceDaily!.languageData) {
        final dateCountMap = <String, int>{};
        for (final dailyData in langData.dailyData) {
          dateCountMap[dailyData.date] = dailyData.count;
        }
        languageDateCountMaps[langData.languageCode] = dateCountMap;
      }
    }

    final languageActualValues = <String, List<int>>{}; // For tooltips
    double maxStackedCount = 1.0;
    if (!isEmpty && widget.practiceDaily != null) {
      for (final langData in widget.practiceDaily!.languageData) {
        final dateCountMap = languageDateCountMaps[langData.languageCode] ?? {};
        final actualValues = <int>[];
        for (int j = 0; j < chartDates.length; j++) {
          final date = chartDates[j];
          actualValues.add(dateCountMap[date] ?? 0);
        }
        languageActualValues[langData.languageCode] = actualValues;
      }
      for (int j = 0; j < chartDates.length; j++) {
        final date = chartDates[j];
        double sum = 0;
        for (final langData in widget.practiceDaily!.languageData) {
          sum += (languageDateCountMaps[langData.languageCode]?[date] ?? 0).toDouble();
        }
        if (sum > maxStackedCount) maxStackedCount = sum;
      }
    }

    return Container(
      margin: EdgeInsets.symmetric(horizontal: widget.horizontalMargin ?? 16.0),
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
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Time per Day',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (context) {
                // Pre-calculate which indices should show labels and their text, avoiding duplicates
                final maxLabels = 10;
                final interval = chartDates.length <= maxLabels 
                    ? 1  // Show all if 10 or fewer
                    : (chartDates.length / maxLabels).ceil();  // Space out if more
                
                final indicesToShow = <int>{};
                // Add indices at intervals (exclude last index to avoid overlap on the right)
                for (int i = 0; i < chartDates.length - 1; i += interval) {
                  indicesToShow.add(i);
                }
                
                // Pre-calculate label text for each index, ensuring no duplicate formatted dates
                final labelMap = <int, String>{};
                final shownDateStrings = <String>{};
                // Keep track of which indices we actually want to show (for double-checking)
                final validIndices = indicesToShow.toSet();
                
                // Sort indices to process in order
                final sortedIndices = indicesToShow.toList()..sort();
                
                for (final index in sortedIndices) {
                  if (index >= 0 && index < chartDates.length) {
                    final dateStr = chartDates[index];
                    String? labelText;
                    
                    try {
                      final date = DateTime.parse(dateStr);
                      final formattedDate = DateFormat('dd/MM').format(date);
                      // Only add if we haven't seen this formatted date before
                      if (!shownDateStrings.contains(formattedDate)) {
                        labelText = formattedDate;
                        shownDateStrings.add(formattedDate);
                        labelMap[index] = labelText;
                      }
                    } catch (_) {
                      // If parsing fails, use the string
                      final displayStr = dateStr.length > 5 ? dateStr.substring(5) : dateStr;
                      if (!shownDateStrings.contains(displayStr)) {
                        labelText = displayStr;
                        shownDateStrings.add(displayStr);
                        labelMap[index] = labelText;
                      }
                    }
                  }
                }
                
                final sharedTitlesData = FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 25,
                      getTitlesWidget: (value, meta) {
                        final index = value.round();
                        if ((value - index).abs() > 0.001) {
                          return const SizedBox.shrink();
                        }
                        if (index >= 0 &&
                            index < chartDates.length &&
                            validIndices.contains(index) &&
                            labelMap.containsKey(index)) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Text(
                              labelMap[index]!,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          );
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 35,
                      getTitlesWidget: (value, meta) {
                        if (value == meta.min || value == meta.max) {
                          return const SizedBox.shrink();
                        }
                        final minutes = value.toInt();
                        if (minutes >= 60) {
                          final hours = (minutes / 60).round();
                          return Text(
                            '${hours}h',
                            style: Theme.of(context).textTheme.bodySmall,
                          );
                        }
                        return Text(
                          '${minutes}m',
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
                );

                final sharedGridData = FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (value) {
                    return FlLine(
                      color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
                      strokeWidth: 1,
                    );
                  },
                );

                final sharedBorderData = FlBorderData(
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
                );

                final maxY = maxStackedCount > 0 ? maxStackedCount * 1.1 : 1.0;

                return SizedBox(
                  height: 200,
                  child: RepaintBoundary(
                    child: BarChart(
                      BarChartData(
                              alignment: BarChartAlignment.spaceAround,
                              maxY: maxY,
                              minY: 0,
                              groupsSpace: 2,
                              gridData: sharedGridData,
                              titlesData: sharedTitlesData,
                              borderData: sharedBorderData,
                              barTouchData: BarTouchData(
                                enabled: !isEmpty,
                                touchTooltipData: BarTouchTooltipData(
                                  getTooltipColor: (_) =>
                                      Theme.of(context).colorScheme.surfaceContainerHighest,
                                  tooltipRoundedRadius: 8,
                                  tooltipPadding: const EdgeInsets.all(8),
                                  tooltipMargin: 8,
                                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                                    if (isEmpty || widget.practiceDaily == null) {
                                      return null;
                                    }
                                    final dayIndex = group.x.toInt();
                                    final dateStr = dayIndex >= 0 && dayIndex < chartDates.length
                                        ? chartDates[dayIndex]
                                        : '';
                                    String dateLabel = dateStr;
                                    try {
                                      final date = DateTime.parse(dateStr);
                                      dateLabel = DateFormat('dd/MM').format(date);
                                    } catch (_) {}
                                    final parts = <String>[dateLabel];
                                    for (int i = 0;
                                        i < widget.practiceDaily!.languageData.length;
                                        i++) {
                                      final langData =
                                          widget.practiceDaily!.languageData[i];
                                      final actualValues =
                                          languageActualValues[langData.languageCode] ?? [];
                                      final value = (dayIndex >= 0 &&
                                              dayIndex < actualValues.length)
                                          ? actualValues[dayIndex]
                                          : 0;
                                      if (value > 0) {
                                        String formatted;
                                        // Chart shows time (minutes) per day
                                        if (value >= 60) {
                                          formatted = '${(value / 60).round()}h';
                                        } else {
                                          formatted = '${value}m';
                                        }
                                        parts.add(
                                            '${_getLanguageName(langData.languageCode)}: $formatted');
                                      }
                                    }
                                    return BarTooltipItem(
                                      parts.join('\n'),
                                      TextStyle(
                                        color: Theme.of(context).colorScheme.onSurface,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              barGroups: isEmpty || widget.practiceDaily == null
                                  ? List.generate(
                                      chartDates.length,
                                      (j) => BarChartGroupData(
                                        x: j,
                                        barRods: [
                                          BarChartRodData(
                                            toY: 0,
                                            fromY: 0,
                                            width: 8,
                                            borderRadius: const BorderRadius.vertical(
                                                top: Radius.circular(4)),
                                          ),
                                        ],
                                      ),
                                    )
                                  : List.generate(chartDates.length, (j) {
                                      final date = chartDates[j];
                                      double fromY = 0;
                                      final rodStackItems = <BarChartRodStackItem>[];
                                      for (final langData
                                          in widget.practiceDaily!.languageData) {
                                        final count = (languageDateCountMaps[
                                                    langData.languageCode]
                                                ?[date] ??
                                            0)
                                            .toDouble();
                                        if (count > 0) {
                                          rodStackItems.add(
                                            BarChartRodStackItem(
                                              fromY,
                                              fromY + count,
                                              languageColorMap[langData.languageCode] ??
                                                  Theme.of(context).colorScheme.primary,
                                            ),
                                          );
                                          fromY += count;
                                        }
                                      }
                                      final barWidth = (32.0 - chartDates.length.clamp(0, 28))
                                          .clamp(6.0, 24.0)
                                          .toDouble();
                                      return BarChartGroupData(
                                        x: j,
                                        barRods: [
                                          BarChartRodData(
                                            fromY: 0,
                                            toY: fromY > 0 ? fromY : 0,
                                            width: barWidth,
                                            borderRadius: const BorderRadius.vertical(
                                                top: Radius.circular(4)),
                                            rodStackItems: rodStackItems,
                                          ),
                                        ],
                                      );
                                    }),
                      ),
                    ),
                  ),
                );
              },
            ),
          
          ],
        ),
      ),
    );
  }
}

