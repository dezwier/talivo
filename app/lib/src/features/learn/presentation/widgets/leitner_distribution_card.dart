import 'package:flutter/material.dart';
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
    
    const maxVisualCardsPerBin = 100;

    // Max visual count for scaling (cap each bin at 50 stripes)
    final maxVisualCount = chartDistribution
        .where((d) => d.count > 0)
        .map((d) => d.count > maxVisualCardsPerBin ? maxVisualCardsPerBin : d.count)
        .fold(0, (a, b) => a > b ? a : b);
    const pastelDarkGreen = Color(0xFF6B8E5A);
    const pastelDarkOrange = Color.fromARGB(255, 222, 222, 222);
    const pastelBlue = Color.fromARGB(255, 86, 165, 197);
    const gold = Color.fromARGB(255, 223, 175, 17);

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
        padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 4.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 0.0),
              child: SizedBox(
                height: 330,
                child: Stack(
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                    if (chartDistribution.isEmpty) return const SizedBox.shrink();

                    const bottomTitlesReservedHeight = 28.0;
                    const topChartPadding = 16.0;
                    const labelYOffset = 14.0;
                    final chartHeight = (constraints.maxHeight - bottomTitlesReservedHeight).clamp(0.0, constraints.maxHeight);
                    final drawableBarHeight = (chartHeight - topChartPadding).clamp(0.0, chartHeight);
                    final unitHeight = maxVisualCount > 0 ? drawableBarHeight / maxVisualCount : 0.0;
                    final numBins = chartDistribution.length;
                    final barWidth = (32.0 - numBins).clamp(8.0, 28.0);
                    final stripeHeight = (unitHeight * 0.85).clamp(1.0, 6.0);

                    String tooltipMessage(LeitnerBinData binData) {
                      final totalCount = binData.count;
                      if (binData.bin == 0) return 'New: $totalCount concepts';
                      final countNotDue = binData.countNotDue;
                      final countDue = binData.countDue;
                      final hasBreakdown = !(countNotDue == 0 && countDue == 0 && totalCount > 0);
                      if (!hasBreakdown) return '$totalCount lemmas';
                      return 'Done: $countNotDue\nDue: $countDue\nTotal: $totalCount';
                    }

                    return Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          bottom: bottomTitlesReservedHeight,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (final binData in chartDistribution)
                                Expanded(
                                  child: Tooltip(
                                    message: tooltipMessage(binData),
                                    waitDuration: Duration.zero,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        if (binData.count > 0)
                                          Positioned(
                                            left: 0,
                                            right: 0,
                                            top: (topChartPadding +
                                                    (drawableBarHeight - ((binData.count > maxVisualCardsPerBin
                                                                    ? maxVisualCardsPerBin
                                                                    : binData.count) *
                                                                unitHeight)) -
                                                    labelYOffset)
                                                .clamp(0.0, chartHeight - 14),
                                            child: Center(
                                              child: Text(
                                                binData.count > maxVisualCardsPerBin ? '100+' : '${binData.count}',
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
                                          ),
                                        Align(
                                          alignment: Alignment.bottomCenter,
                                          child: SizedBox(
                                            width: barWidth,
                                            height: (binData.count > maxVisualCardsPerBin ? maxVisualCardsPerBin : binData.count) * unitHeight,
                                            child: Stack(
                                              children: [
                                                for (int cardIndex = 0;
                                                    cardIndex < (binData.count > maxVisualCardsPerBin ? maxVisualCardsPerBin : binData.count);
                                                    cardIndex++)
                                                  Positioned(
                                                    left: 0,
                                                    right: 0,
                                                    bottom: cardIndex * unitHeight,
                                                    child: Container(
                                                      height: stripeHeight,
                                                      decoration: BoxDecoration(
                                                        color: (() {
                                                          if (binData.bin == 0) return pastelDarkGreen;
                                                          final fallbackNotDue =
                                                              (binData.countNotDue == 0 && binData.countDue == 0 && binData.count > 0)
                                                                  ? binData.count
                                                                  : binData.countNotDue;
                                                          final visualCount = binData.count > maxVisualCardsPerBin
                                                              ? maxVisualCardsPerBin
                                                              : binData.count;
                                                          final visualNotDueCount = binData.count > 0
                                                              ? ((fallbackNotDue / binData.count) * visualCount).round().clamp(0, visualCount)
                                                              : 0;
                                                          final notDueColor = binData.bin >= 10 ? gold : pastelBlue;
                                                          return cardIndex < visualNotDueCount ? notDueColor : pastelDarkOrange;
                                                        })(),
                                                        borderRadius: BorderRadius.circular(1.5),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: bottomTitlesReservedHeight,
                          child: Row(
                            children: [
                              for (final binData in chartDistribution)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 3.0),
                                    child: Text(
                                      binData.bin == 0 ? 'New' : '${binData.bin}',
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                      },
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

