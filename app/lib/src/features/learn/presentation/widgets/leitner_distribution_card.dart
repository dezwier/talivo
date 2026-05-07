import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

/// Widget displaying Leitner bin distribution as a bar chart.
/// Max bins shown are derived from distribution data (minimum 10). Bin 10+ use gold for "not due".
class LeitnerDistributionCard extends StatefulWidget {
  final LeitnerDistribution distribution;
  final int userId;
  final VoidCallback? onFilterPressed;
  final ValueChanged<LeitnerBinData>? onBinTap;
  /// For tutorial overlay targeting (e.g. filter control).
  final Key? filterKey;

  const LeitnerDistributionCard({
    super.key,
    required this.distribution,
    required this.userId,
    this.onFilterPressed,
    this.onBinTap,
    this.filterKey,
  });

  @override
  State<LeitnerDistributionCard> createState() => _LeitnerDistributionCardState();
}

class _LeitnerDistributionCardState extends State<LeitnerDistributionCard> {
  /// When false, show full range (New through 10 or max). When true, zoom to learning only (bins 1..9).
  bool _zoomToLearning = false;
  static const _leitnerBackgroundAsset =
      'assets/images/learn_hub_background.png';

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
    const minVisualScaleCards = 50;

    // Max visual count for scaling (cap each bin at 50 stripes)
    final maxVisualCountFromData = chartDistribution
        .where((d) => d.count > 0)
        .map((d) => d.count > maxVisualCardsPerBin ? maxVisualCardsPerBin : d.count)
        .fold(0, (a, b) => a > b ? a : b);
    final maxVisualCount = maxVisualCountFromData <= 0
        ? 0
        : maxVisualCountFromData < minVisualScaleCards
            ? minVisualScaleCards
            : maxVisualCountFromData;
    const pastelDarkGreen = Color(0xFF6B8E5A);
    const pastelDarkOrange = Color.fromARGB(255, 190, 190, 190);
    const pastelBlue = Color.fromARGB(255, 86, 165, 197);
    const gold = Color.fromARGB(255, 223, 175, 17);
    final colorScheme = Theme.of(context).colorScheme;

    Widget buildMiniFabIconButton({
      required IconData icon,
      required VoidCallback? onTap,
      required String tooltip,
      required Color iconColor,
      required Key? key,
      Color? backgroundColor,
    }) {
      return Tooltip(
        message: tooltip,
        waitDuration: Duration.zero,
        excludeFromSemantics: true,
        child: Material(
          key: key,
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: Ink(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: backgroundColor ?? colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.28),
                width: 0.8,
              ),
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(10),
              child: Icon(
                icon,
                size: 16,
                color: iconColor,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 0.0),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 14,
            spreadRadius: 0.5,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Opacity(
                opacity: 0.24,
                child: Transform.scale(
                  scale: 1.12,
                  alignment: const Alignment(0.0, -0.55),
                  child: Image.asset(
                    _leitnerBackgroundAsset,
                    fit: BoxFit.cover,
                    alignment: const Alignment(0.0, -0.55),
                  ),
                ),
              ),
            ),
          ),
          Padding(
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

                    const bottomTitlesReservedHeight = 38.0;
                    const barsBottomReservedHeight = 25.0;
                    const topChartPadding = 12.0;
                    const labelYOffset = 3;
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

                    Color axisBadgeColor(LeitnerBinData binData) {
                      if (binData.bin == 0) return pastelDarkGreen;
                      final fallbackNotDue =
                          (binData.countNotDue == 0 &&
                                  binData.countDue == 0 &&
                                  binData.count > 0)
                              ? binData.count
                              : binData.countNotDue;
                      final dueCount = (binData.count - fallbackNotDue).clamp(0, binData.count);
                      final notDueColor = binData.bin >= 10 ? gold : pastelBlue;
                      return fallbackNotDue >= dueCount ? notDueColor : pastelDarkOrange;
                    }

                    // Small deterministic jitter so x-axis badges are not perfectly aligned.
                    double axisBadgeJitterTop(LeitnerBinData binData) {
                      final seed = (binData.bin * 37 + chartDistribution.length * 17) % 5;
                      return seed.toDouble(); // 0..4 px
                    }

                    return Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          bottom: barsBottomReservedHeight,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (final binData in chartDistribution)
                                Expanded(
                                  child: Tooltip(
                                    message: tooltipMessage(binData),
                                    waitDuration: Duration.zero,
                                    child: InkWell(
                                      onTap: widget.onBinTap == null
                                          ? null
                                          : () => widget.onBinTap!(binData),
                                      borderRadius: BorderRadius.circular(6),
                                      child: SizedBox.expand(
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
                                                maxLines: 1,
                                                softWrap: false,
                                                overflow: TextOverflow.visible,
                                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                      color: (() {
                                                        if (binData.bin == 0) {
                                                          return pastelDarkGreen.withValues(alpha: 0.85);
                                                        }
                                                        final fallbackNotDue =
                                                            (binData.countNotDue == 0 &&
                                                                    binData.countDue == 0 &&
                                                                    binData.count > 0)
                                                                ? binData.count
                                                                : binData.countNotDue;
                                                        final dueCount =
                                                            (binData.count - fallbackNotDue)
                                                                .clamp(0, binData.count);
                                                        final notDueColor =
                                                            binData.bin >= 10 ? gold : pastelBlue;
                                                        final dominantColor =
                                                            fallbackNotDue >= dueCount
                                                                ? notDueColor
                                                                : pastelDarkOrange;
                                                        return dominantColor.withValues(alpha: 0.9);
                                                      })(),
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
                                                          final baseColor = cardIndex < visualNotDueCount
                                                              ? notDueColor
                                                              : pastelDarkOrange;
                                                          // Add a very subtle fade near the bottom of each bar.
                                                          final bottomFadeAlpha = cardIndex == 0
                                                              ? 0.42
                                                              : (cardIndex == 1
                                                                  ? 0.58
                                                                  : (cardIndex == 2 ? 0.74 : 1.0));
                                                          return baseColor.withValues(alpha: bottomFadeAlpha);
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
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final badgeTopOffsets = <double>[
                                for (final binData in chartDistribution)
                                  2.0 + axisBadgeJitterTop(binData),
                              ];
                              return Stack(
                                children: [
                                  Positioned.fill(
                                    child: CustomPaint(
                                      painter: _AxisCenterConnectorPainter(
                                        badgeTopOffsets: badgeTopOffsets,
                                        lineColor: colorScheme.onSurface.withValues(alpha: 0.3),
                                        badgeDiameter: 20,
                                        lineYOffset: 7,
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      for (int i = 0; i < chartDistribution.length; i++)
                                        Expanded(
                                          child: Padding(
                                            padding: EdgeInsets.only(top: badgeTopOffsets[i]),
                                            child: Center(
                                              child: Material(
                                                color: Colors.transparent,
                                                shape: const CircleBorder(),
                                                child: InkWell(
                                                  onTap: widget.onBinTap == null
                                                      ? null
                                                      : () => widget.onBinTap!(chartDistribution[i]),
                                                  customBorder: const CircleBorder(),
                                                  child: Container(
                                                    width: 20,
                                                    height: 20,
                                                    decoration: BoxDecoration(
                                                      color: Colors.white.withValues(alpha: 0.94),
                                                      shape: BoxShape.circle,
                                                      border: Border.all(
                                                        color: colorScheme.outline.withValues(alpha: 0.18),
                                                        width: 0.8,
                                                      ),
                                                    ),
                                                    child: Center(
                                                      child: Container(
                                                        width: 15.5,
                                                        height: 15.5,
                                                        decoration: BoxDecoration(
                                                          color: axisBadgeColor(chartDistribution[i]),
                                                          shape: BoxShape.circle,
                                                        ),
                                                        child: Center(
                                                          child: Text(
                                                            chartDistribution[i].bin == 0
                                                                ? 'N'
                                                                : '${chartDistribution[i].bin}',
                                                            textAlign: TextAlign.center,
                                                            maxLines: 1,
                                                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                                                  color: Colors.white,
                                                                  fontSize: 9,
                                                                  fontWeight: FontWeight.w700,
                                                                ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              );
                            },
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
                            buildMiniFabIconButton(
                              icon: Icons.filter_list,
                              onTap: widget.onFilterPressed,
                              tooltip: AppLocalizations.of(context)!.filterFiltersTitle,
                              iconColor: colorScheme.onSurface.withValues(alpha: 0.88),
                              key: widget.filterKey,
                            ),
                            if (canShowZoomToggle) const SizedBox(width: 6),
                          ],
                          if (canShowZoomToggle)
                            buildMiniFabIconButton(
                              icon: Icons.zoom_in_map,
                              onTap: () {
                                setState(() => _zoomToLearning = !_zoomToLearning);
                              },
                              tooltip: _zoomToLearning
                                  ? AppLocalizations.of(context)!.learnShowAllBins
                                  : AppLocalizations.of(context)!.learnZoomToLearningBins,
                              iconColor: _zoomToLearning
                                  ? colorScheme.onPrimaryContainer
                                  : colorScheme.onSurface.withValues(alpha: 0.88),
                              key: null,
                              backgroundColor: _zoomToLearning
                                  ? colorScheme.primaryContainer
                                  : colorScheme.surfaceContainerHighest,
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
        ],
      ),
    );
  }
}

class _AxisCenterConnectorPainter extends CustomPainter {
  final List<double> badgeTopOffsets;
  final Color lineColor;
  final double badgeDiameter;
  final double lineYOffset;

  const _AxisCenterConnectorPainter({
    required this.badgeTopOffsets,
    required this.lineColor,
    required this.badgeDiameter,
    this.lineYOffset = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (badgeTopOffsets.length < 2) return;
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final slotWidth = size.width / badgeTopOffsets.length;
    final path = Path();
    for (int i = 0; i < badgeTopOffsets.length; i++) {
      final x = slotWidth * (i + 0.5);
      final y = badgeTopOffsets[i] + (badgeDiameter / 2) + lineYOffset;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _AxisCenterConnectorPainter oldDelegate) {
    return oldDelegate.badgeTopOffsets != badgeTopOffsets ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.badgeDiameter != badgeDiameter ||
        oldDelegate.lineYOffset != lineYOffset;
  }
}

