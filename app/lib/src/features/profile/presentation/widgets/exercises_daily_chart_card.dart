import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:intl/intl.dart';

/// Widget displaying practice data per language per day.
/// Non-cumulative mode uses a bar chart; cumulative mode uses an area line chart.
class ExercisesDailyChartCard extends StatefulWidget {
  final PracticeDaily? practiceDaily;
  final List<Language> languages;
  final String initialMetricType;
  final ValueChanged<String>? onMetricTypeChanged;
  final bool isCumulative;
  final ValueChanged<bool>? onCumulativeChanged;
  final double? horizontalMargin;

  const ExercisesDailyChartCard({
    super.key,
    this.practiceDaily,
    required this.languages,
    this.initialMetricType = 'lemmas',
    this.onMetricTypeChanged,
    this.isCumulative = false,
    this.onCumulativeChanged,
    this.horizontalMargin,
  });

  @override
  State<ExercisesDailyChartCard> createState() => _ExercisesDailyChartCardState();
}

class _ExercisesDailyChartCardState extends State<ExercisesDailyChartCard> {
  late String _selectedMetricType;

  @override
  void initState() {
    super.initState();
    _selectedMetricType = widget.initialMetricType;
  }

  @override
  void didUpdateWidget(ExercisesDailyChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Update selected metric type if it changed from parent
    if (widget.initialMetricType != oldWidget.initialMetricType) {
      _selectedMetricType = widget.initialMetricType;
    }
  }

  String _getTitle() {
    final baseTitle = switch (_selectedMetricType) {
      'lemmas' => 'Learned',
      'cards_made' => 'Created',
      'time' => 'Time',
      'words' => 'Words',
      _ => 'Learned',
    };
    
    if (widget.isCumulative) {
      return 'Cumulative $baseTitle';
    }
    
    return '$baseTitle per Day';
  }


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

  Widget _buildMetricIconButton(String metricType, IconData icon, String tooltip) {
    final isSelected = _selectedMetricType == metricType;
    return Tooltip(
      message: tooltip,
      waitDuration: Duration.zero,
      excludeFromSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            setState(() {
              _selectedMetricType = metricType;
            });
            // Notify parent to reload data with new metric type
            widget.onMetricTypeChanged?.call(metricType);
          },
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              icon,
              size: 15,
              color: isSelected
                  ? Theme.of(context).colorScheme.onPrimaryContainer
                  : Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCumulativeIconButton() {
    final isSelected = widget.isCumulative;
    return Tooltip(
      message: 'Cumulative',
      waitDuration: Duration.zero,
      excludeFromSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onCumulativeChanged != null
              ? () {
                  widget.onCumulativeChanged!(!widget.isCumulative);
                }
              : null,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              Icons.trending_up,
              size: 15,
              color: isSelected
                  ? Theme.of(context).colorScheme.onPrimaryContainer
                  : Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
            ),
          ),
        ),
      ),
    );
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

    // Helper function to determine visible indices - include all dates so zeros are shown
    Set<int> _getVisibleIndices(List<int> values) {
      final visibleIndices = <int>{};
      for (int i = 0; i < values.length; i++) {
        visibleIndices.add(i);
      }
      return visibleIndices;
    }
    
    // Helper function to group visible indices into consecutive segments
    List<List<int>> _groupIntoConsecutiveSegments(Set<int> indices) {
      if (indices.isEmpty) return [];
      
      final sortedIndices = indices.toList()..sort();
      final segments = <List<int>>[];
      List<int>? currentSegment;
      
      for (final index in sortedIndices) {
        if (currentSegment == null || index != currentSegment.last + 1) {
          // Start a new segment
          currentSegment = [index];
          segments.add(currentSegment);
        } else {
          // Continue current segment
          currentSegment.add(index);
        }
      }
      
      return segments;
    }
    
    // Build stacked spots for each language, grouped by segments
    // Each language can have multiple segments (one LineChartBarData per segment)
    final languageSegments = <String, List<List<FlSpot>>>{}; // Language -> List of segments (each segment is a list of spots)
    final languageActualValues = <String, List<int>>{}; // Store actual values for tooltips
    final languageVisibleIndices = <String, Set<int>>{}; // Store visible indices for each language
    double maxStackedCount = 1.0;
    
    if (!isEmpty && widget.practiceDaily != null) {
      // For cumulative mode, pre-process all languages to fill in missing dates
      // with carried-forward values. This ensures consistent cumulative values.
      final filledLanguageDateCountMaps = <String, Map<String, int>>{};
      
      if (widget.isCumulative) {
        // Pre-process: fill missing dates with last known cumulative value for each language
        for (final langData in widget.practiceDaily!.languageData) {
          final dateCountMap = languageDateCountMaps[langData.languageCode] ?? {};
          final filledMap = <String, int>{};
          int lastKnownValue = 0;
          
          for (final date in sortedDates) {
            if (dateCountMap.containsKey(date)) {
              lastKnownValue = dateCountMap[date]!;
            }
            // Always set the value (either from data or carried forward)
            filledMap[date] = lastKnownValue;
          }
          
          filledLanguageDateCountMaps[langData.languageCode] = filledMap;
        }
      }
      
      for (int i = 0; i < widget.practiceDaily!.languageData.length; i++) {
        final langData = widget.practiceDaily!.languageData[i];
        final actualValues = <int>[];
        
        // Use filled map for cumulative mode, original map for non-cumulative
        final dateCountMap = widget.isCumulative
            ? (filledLanguageDateCountMaps[langData.languageCode] ?? {})
            : (languageDateCountMaps[langData.languageCode] ?? {});
        
        // Collect all actual values for this language (chart: last 30 days only)
        for (int j = 0; j < chartDates.length; j++) {
          final date = chartDates[j];
          final count = dateCountMap[date] ?? 0;
          actualValues.add(count);
        }
        
        // Determine which indices should be visible for this language
        final visibleIndices = _getVisibleIndices(actualValues);
        languageVisibleIndices[langData.languageCode] = visibleIndices;
        languageActualValues[langData.languageCode] = actualValues;
        
        // Group visible indices into consecutive segments
        final segments = _groupIntoConsecutiveSegments(visibleIndices);
        final segmentSpots = <List<FlSpot>>[];
        
        // Create spots for each segment with stacked values
        // When cumulative: values are already cumulative per language (from backend),
        // and we stack them (sum all languages) just like in non-cumulative mode
        for (final segment in segments) {
          final spots = <FlSpot>[];
          for (final j in segment) {
            final date = chartDates[j];
            
            // Calculate stacked value: sum of all previous languages + current language
            // For cumulative mode: this stacks the cumulative values per language
            // For non-cumulative mode: this stacks the daily values per language
            double stackedValue = 0.0;
            
            for (int k = 0; k <= i; k++) {
              final prevLangData = widget.practiceDaily!.languageData[k];
              
              // Use filled map for cumulative mode, original map for non-cumulative
              final prevDateCountMap = widget.isCumulative
                  ? (filledLanguageDateCountMaps[prevLangData.languageCode] ?? {})
                  : (languageDateCountMaps[prevLangData.languageCode] ?? {});
              
              final prevCount = prevDateCountMap[date] ?? 0;
              stackedValue += prevCount.toDouble();
            }
            
            spots.add(FlSpot(j.toDouble(), stackedValue));
            
            // Update max count for scaling
            if (stackedValue > maxStackedCount) {
              maxStackedCount = stackedValue;
            }
          }
          segmentSpots.add(spots);
        }
        
        languageSegments[langData.languageCode] = segmentSpots;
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _getTitle(),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    // Cumulative toggle on the left
                    _buildCumulativeIconButton(),
                    const SizedBox(width: 18),
                    _buildMetricIconButton(
                      'cards_made',
                      Icons.edit_outlined,
                      'Cards Made',
                    ),
                    const SizedBox(width: 3),
                    _buildMetricIconButton(
                      'lemmas',
                      Icons.school,
                      'Cards Learned',
                    ),
                    const SizedBox(width: 3),
                    _buildMetricIconButton(
                      'words',
                      Icons.abc,
                      'Words',
                    ),
                    const SizedBox(width: 3),
                    _buildMetricIconButton(
                      'time',
                      Icons.access_time,
                      'Time',
                    ),
                  ],
                ),
              ],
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
                        if (_selectedMetricType == 'time') {
                          final minutes = value.toInt();
                          if (minutes >= 60) {
                            final hours = (minutes / 60).round();
                            return Text(
                              '${hours}h',
                              style: Theme.of(context).textTheme.bodySmall,
                            );
                          } else {
                            return Text(
                              '${minutes}m',
                              style: Theme.of(context).textTheme.bodySmall,
                            );
                          }
                        } else {
                          return Text(
                            value.toInt().toString(),
                            style: Theme.of(context).textTheme.bodySmall,
                          );
                        }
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
                    child: widget.isCumulative
                        ? LineChart(
                            LineChartData(
                              gridData: sharedGridData,
                              titlesData: sharedTitlesData,
                              borderData: sharedBorderData,
                              minX: 0,
                              maxX: (chartDates.length - 1).toDouble(),
                              minY: 0,
                              maxY: maxY,
                              lineTouchData: LineTouchData(
                                enabled: !isEmpty,
                                touchTooltipData: LineTouchTooltipData(
                                  getTooltipColor: (_) =>
                                      Theme.of(context).colorScheme.surfaceContainerHighest,
                                  getTooltipItems: (List<LineBarSpot> touchedSpots) {
                                    if (isEmpty || widget.practiceDaily == null) return [];
                                    final barIndexToLanguageIndex = <int, int>{};
                                    int currentBarIndex = 0;
                                    for (int langIndex = 0;
                                        langIndex < widget.practiceDaily!.languageData.length;
                                        langIndex++) {
                                      final langData =
                                          widget.practiceDaily!.languageData[langIndex];
                                      final segments =
                                          languageSegments[langData.languageCode] ?? [];
                                      for (final _ in segments) {
                                        barIndexToLanguageIndex[currentBarIndex] = langIndex;
                                        currentBarIndex++;
                                      }
                                    }
                                    return touchedSpots.map((LineBarSpot touchedSpot) {
                                      final languageIndex =
                                          barIndexToLanguageIndex[touchedSpot.barIndex];
                                      if (languageIndex != null &&
                                          languageIndex >= 0 &&
                                          languageIndex <
                                              widget.practiceDaily!.languageData.length) {
                                        final langData =
                                            widget.practiceDaily!.languageData[languageIndex];
                                        final languageCode = langData.languageCode;
                                        final languageName = _getLanguageName(languageCode);
                                        final dateIndex = touchedSpot.x.round();
                                        final actualValues =
                                            languageActualValues[languageCode] ?? [];
                                        final actualValue =
                                            (dateIndex >= 0 && dateIndex < actualValues.length)
                                                ? actualValues[dateIndex]
                                                : touchedSpot.y.toInt();
                                        String formattedValue;
                                        if (_selectedMetricType == 'time') {
                                          final minutes = actualValue;
                                          if (minutes >= 60) {
                                            formattedValue =
                                                '${(minutes / 60).round()}h';
                                          } else {
                                            formattedValue = '${minutes}m';
                                          }
                                        } else {
                                          formattedValue = actualValue.toString();
                                        }
                                        return LineTooltipItem(
                                          '$languageName: $formattedValue',
                                          TextStyle(
                                            color: languageColorMap[languageCode] ?? Colors.black,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        );
                                      }
                                      return null;
                                    }).toList();
                                  },
                                ),
                              ),
                              lineBarsData: isEmpty || widget.practiceDaily == null
                                  ? []
                                  : widget.practiceDaily!.languageData.expand((langData) {
                                      final segments =
                                          languageSegments[langData.languageCode] ?? [];
                                      final color = languageColorMap[langData.languageCode] ??
                                          Theme.of(context).colorScheme.primary;
                                      return segments.map((spots) {
                                        return LineChartBarData(
                                          spots: spots,
                                          isCurved: true,
                                          color: color,
                                          barWidth: 2,
                                          isStrokeCapRound: true,
                                          dotData: const FlDotData(show: false),
                                          belowBarData: BarAreaData(
                                            show: true,
                                            color: color.withOpacity(0.2),
                                          ),
                                        );
                                      });
                                    }).toList(),
                            ),
                          )
                        : BarChart(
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
                                        if (_selectedMetricType == 'time') {
                                          if (value >= 60) {
                                            formatted = '${(value / 60).round()}h';
                                          } else {
                                            formatted = '${value}m';
                                          }
                                        } else {
                                          formatted = value.toString();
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

