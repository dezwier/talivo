import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Widget displaying Leitner bin distribution as a bar chart.
/// Max bins shown are derived from distribution data (minimum graduation bin).
class LeitnerDistributionCard extends StatefulWidget {
  final LeitnerDistribution distribution;
  final int userId;
  final ValueChanged<LeitnerBinData>? onBinTap;
  const LeitnerDistributionCard({
    super.key,
    required this.distribution,
    required this.userId,
    this.onBinTap,
  });

  @override
  State<LeitnerDistributionCard> createState() =>
      _LeitnerDistributionCardState();
}

class _LeitnerDistributionCardState extends State<LeitnerDistributionCard> {
  @override
  Widget build(BuildContext context) {
    final newConceptsCount = widget.distribution.newConceptsCount;

    final graduationBin = widget.distribution.graduationBin;

    // Always show New (0) to graduation bin; if user has higher bins, show New to max.
    final maxBinFromData = widget.distribution.distribution.isEmpty
        ? graduationBin
        : widget.distribution.distribution
            .map((d) => d.bin)
            .reduce((a, b) => a > b ? a : b);
    final defaultMaxBin = graduationBin;
    final fullRangeMaxBin =
        maxBinFromData < defaultMaxBin ? defaultMaxBin : maxBinFromData;

    final effectiveMaxBin = fullRangeMaxBin;

    // Create a map of bin -> LeitnerBinData for quick lookup
    final binDataMap = <int, LeitnerBinData>{};
    for (final binData in widget.distribution.distribution) {
      binDataMap[binData.bin] = binData;
    }

    // Bins effectiveMinBin..effectiveMaxBin (with placeholders for missing). When showing New bar, start at 1 to avoid duplicating bin 0.
    final binsDistribution = <LeitnerBinData>[];
    const rangeStart = 1;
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

    // Chart data: include "New" bar(s) at x=0, then bins. Over 100 new cards
    // split into two New columns so the pile is not capped as a single 100+ bar.
    final chartDistribution = <LeitnerBinData>[
      for (final count in LeitnerBinChrome.splitNewBinCounts(newConceptsCount))
        LeitnerBinData(
          bin: 0,
          count: count,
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
        .map((d) =>
            d.count > maxVisualCardsPerBin ? maxVisualCardsPerBin : d.count)
        .fold(0, (a, b) => a > b ? a : b);
    final maxVisualCount = maxVisualCountFromData <= 0
        ? 0
        : maxVisualCountFromData < minVisualScaleCards
            ? minVisualScaleCards
            : maxVisualCountFromData;
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;

    Color binFill(LeitnerBinData binData) => LeitnerBinChrome.fillForBin(
          binData.bin,
          graduationBin: graduationBin,
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 4.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 0.0),
            child: SizedBox(
              height: 354,
              child: Stack(
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      if (chartDistribution.isEmpty)
                        return const SizedBox.shrink();

                      const bottomTitlesReservedHeight = 62.0;
                      const barsBottomReservedHeight = 32.0;
                      const topChartPadding = 7.0;
                      const labelYOffset = 3;
                      final chartHeight =
                          (constraints.maxHeight - bottomTitlesReservedHeight)
                              .clamp(0.0, constraints.maxHeight);
                      final drawableBarHeight = (chartHeight - topChartPadding)
                          .clamp(0.0, chartHeight);
                      final unitHeight = maxVisualCount > 0
                          ? drawableBarHeight / maxVisualCount
                          : 0.0;
                      final numBins = chartDistribution.length;
                      final barWidth = (32.0 - numBins).clamp(8.0, 28.0);
                      final stripeHeight = (unitHeight * 0.85).clamp(1.0, 6.0);

                      String tooltipMessage(LeitnerBinData binData) {
                        final totalCount = binData.count;
                        if (binData.bin == 0)
                          return 'New: $totalCount concepts';
                        final countNotDue = binData.countNotDue;
                        final countDue = binData.countDue;
                        final hasBreakdown = !(countNotDue == 0 &&
                            countDue == 0 &&
                            totalCount > 0);
                        if (!hasBreakdown) return '$totalCount lemmas';
                        return 'Done: $countNotDue\nDue: $countDue\nTotal: $totalCount';
                      }

                      Color axisBadgeColor(LeitnerBinData binData) {
                        if (binData.bin == 0) return binFill(binData);
                        final fallbackNotDue = (binData.countNotDue == 0 &&
                                binData.countDue == 0 &&
                                binData.count > 0)
                            ? binData.count
                            : binData.countNotDue;
                        final dueCount = (binData.count - fallbackNotDue)
                            .clamp(0, binData.count);
                        final notDueColor = binFill(binData);
                        return fallbackNotDue >= dueCount
                            ? notDueColor
                            : LeitnerBinChrome.dueOrange;
                      }

                      // Small deterministic jitter so x-axis badges are not perfectly aligned.
                      double axisBadgeJitterTop(LeitnerBinData binData) {
                        final seed =
                            (binData.bin * 37 + chartDistribution.length * 17) %
                                5;
                        return seed.toDouble(); // 0..4 px
                      }

                      // Deterministic per-card jitter so bars feel like stacked cards.
                      double cardHorizontalJitter(
                          LeitnerBinData binData, int cardIndex) {
                        int seed = binData.bin * 73856093 ^
                            cardIndex * 19349663 ^
                            widget.userId * 83492791;
                        // Mix bits to avoid obvious repeating patterns.
                        seed ^= (seed >> 13);
                        seed *= 1274126177;
                        seed ^= (seed >> 16);
                        final normalized =
                            (seed & 0x7fffffff) / 0x7fffffff; // 0..1
                        return (normalized * 2.0) - 1.0; // -2..+2 px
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
                                                          (drawableBarHeight -
                                                              ((binData.count >
                                                                          maxVisualCardsPerBin
                                                                      ? maxVisualCardsPerBin
                                                                      : binData
                                                                          .count) *
                                                                  unitHeight)) -
                                                          labelYOffset)
                                                      .clamp(0.0,
                                                          chartHeight - 14),
                                                  child: Center(
                                                    child: Text(
                                                      binData.count >
                                                              maxVisualCardsPerBin
                                                          ? '100+'
                                                          : '${binData.count}',
                                                      textAlign:
                                                          TextAlign.center,
                                                      maxLines: 1,
                                                      softWrap: false,
                                                      overflow:
                                                          TextOverflow.visible,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                            color: (() {
                                                              if (binData.bin ==
                                                                  0) {
                                                                return binFill(
                                                                        binData)
                                                                    .withValues(
                                                                        alpha:
                                                                            0.85);
                                                              }
                                                              final fallbackNotDue = (binData
                                                                              .countNotDue ==
                                                                          0 &&
                                                                      binData.countDue ==
                                                                          0 &&
                                                                      binData.count >
                                                                          0)
                                                                  ? binData
                                                                      .count
                                                                  : binData
                                                                      .countNotDue;
                                                              final dueCount = (binData
                                                                          .count -
                                                                      fallbackNotDue)
                                                                  .clamp(
                                                                      0,
                                                                      binData
                                                                          .count);
                                                              final notDueColor =
                                                                  binFill(
                                                                      binData);
                                                              final dominantColor =
                                                                  fallbackNotDue >=
                                                                          dueCount
                                                                      ? notDueColor
                                                                      : LeitnerBinChrome
                                                                          .dueOrange;
                                                              return dominantColor
                                                                  .withValues(
                                                                      alpha:
                                                                          0.9);
                                                            })(),
                                                            fontWeight:
                                                                FontWeight.w500,
                                                          ),
                                                    ),
                                                  ),
                                                ),
                                              Align(
                                                alignment:
                                                    Alignment.bottomCenter,
                                                child: SizedBox(
                                                  width: barWidth,
                                                  height: (binData.count >
                                                              maxVisualCardsPerBin
                                                          ? maxVisualCardsPerBin
                                                          : binData.count) *
                                                      unitHeight,
                                                  child: Stack(
                                                    children: [
                                                      for (int cardIndex = 0;
                                                          cardIndex <
                                                              (binData.count >
                                                                      maxVisualCardsPerBin
                                                                  ? maxVisualCardsPerBin
                                                                  : binData
                                                                      .count);
                                                          cardIndex++)
                                                        Builder(
                                                          builder: (context) {
                                                            final jitterX =
                                                                cardHorizontalJitter(
                                                                    binData,
                                                                    cardIndex);
                                                            return Positioned(
                                                              left: jitterX > 0
                                                                  ? jitterX
                                                                  : 0,
                                                              right: jitterX < 0
                                                                  ? -jitterX
                                                                  : 0,
                                                              bottom: cardIndex *
                                                                  unitHeight,
                                                              child: Container(
                                                                height:
                                                                    stripeHeight,
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color: (() {
                                                                    final bottomFadeAlpha = cardIndex ==
                                                                            0
                                                                        ? 0.42
                                                                        : (cardIndex ==
                                                                                1
                                                                            ? 0.58
                                                                            : (cardIndex == 2
                                                                                ? 0.74
                                                                                : 1.0));
                                                                    if (binData
                                                                            .bin ==
                                                                        0) {
                                                                      return binFill(
                                                                              binData)
                                                                          .withValues(
                                                                              alpha: bottomFadeAlpha);
                                                                    }
                                                                    final fallbackNotDue = (binData.countNotDue == 0 &&
                                                                            binData.countDue ==
                                                                                0 &&
                                                                            binData.count >
                                                                                0)
                                                                        ? binData
                                                                            .count
                                                                        : binData
                                                                            .countNotDue;
                                                                    final visualCount = binData.count >
                                                                            maxVisualCardsPerBin
                                                                        ? maxVisualCardsPerBin
                                                                        : binData
                                                                            .count;
                                                                    final visualNotDueCount = binData.count >
                                                                            0
                                                                        ? ((fallbackNotDue / binData.count) *
                                                                                visualCount)
                                                                            .round()
                                                                            .clamp(0,
                                                                                visualCount)
                                                                        : 0;
                                                                    final notDueColor =
                                                                        binFill(
                                                                            binData);
                                                                    final baseColor = cardIndex <
                                                                            visualNotDueCount
                                                                        ? notDueColor
                                                                        : LeitnerBinChrome
                                                                            .dueOrange;
                                                                    // Add a very subtle fade near the bottom of each bar.
                                                                    return baseColor
                                                                        .withValues(
                                                                            alpha:
                                                                                bottomFadeAlpha);
                                                                  })(),
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              1.5),
                                                                ),
                                                              ),
                                                            );
                                                          },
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
                            child: Column(
                              children: [
                                SizedBox(
                                  height: 34,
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
                                              painter:
                                                  _AxisCenterConnectorPainter(
                                                badgeTopOffsets:
                                                    badgeTopOffsets,
                                                lineColor: colorScheme.onSurface
                                                    .withValues(alpha: 0.3),
                                                badgeDiameter: 20,
                                                lineYOffset: 7,
                                              ),
                                            ),
                                          ),
                                          Row(
                                            children: [
                                              for (int i = 0;
                                                  i < chartDistribution.length;
                                                  i++)
                                                Expanded(
                                                  child: Padding(
                                                    padding: EdgeInsets.only(
                                                      top: badgeTopOffsets[i],
                                                    ),
                                                    child: Center(
                                                      child: Material(
                                                        color:
                                                            Colors.transparent,
                                                        shape:
                                                            const CircleBorder(),
                                                        child: InkWell(
                                                          onTap: widget
                                                                      .onBinTap ==
                                                                  null
                                                              ? null
                                                              : () => widget
                                                                      .onBinTap!(
                                                                    chartDistribution[
                                                                        i],
                                                                  ),
                                                          customBorder:
                                                              const CircleBorder(),
                                                          child: Container(
                                                            width: 20,
                                                            height: 20,
                                                            decoration:
                                                                BoxDecoration(
                                                              color: Colors
                                                                  .white
                                                                  .withValues(
                                                                alpha: 0.94,
                                                              ),
                                                              shape: BoxShape
                                                                  .circle,
                                                              border:
                                                                  Border.all(
                                                                color: colorScheme
                                                                    .outline
                                                                    .withValues(
                                                                  alpha: 0.18,
                                                                ),
                                                                width: 0.8,
                                                              ),
                                                            ),
                                                            child: Center(
                                                              child: Container(
                                                                width: 15.5,
                                                                height: 15.5,
                                                                decoration:
                                                                    BoxDecoration(
                                                                  color:
                                                                      axisBadgeColor(
                                                                    chartDistribution[
                                                                        i],
                                                                  ),
                                                                  shape: BoxShape
                                                                      .circle,
                                                                ),
                                                                child: Center(
                                                                  child: Text(
                                                                    chartDistribution[i].bin ==
                                                                            0
                                                                        ? 'N'
                                                                        : '${chartDistribution[i].bin}',
                                                                    textAlign:
                                                                        TextAlign
                                                                            .center,
                                                                    maxLines: 1,
                                                                    style: Theme.of(
                                                                            context)
                                                                        .textTheme
                                                                        .labelSmall
                                                                        ?.copyWith(
                                                                          color:
                                                                              Colors.white,
                                                                          fontSize:
                                                                              9,
                                                                          fontWeight:
                                                                              FontWeight.w700,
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
                                Expanded(
                                  child: Row(
                                    children: [
                                      for (final span in _leitnerGroupSpans(
                                        chartDistribution,
                                        graduationBin,
                                      ))
                                        Expanded(
                                          flex: span.flex,
                                          child: Text(
                                            _leitnerGroupLabel(
                                                span.group, l10n),
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: LeitnerBinChrome
                                                      .fillForGroup(span.group),
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 9,
                                                  height: 1.15,
                                                ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const Positioned(
                    top: 8,
                    right: 0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox.shrink(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

List<({LeitnerBinGroup group, int flex})> _leitnerGroupSpans(
  List<LeitnerBinData> chart,
  int graduationBin,
) {
  final groups = <({LeitnerBinGroup group, int flex})>[];
  for (final binData in chart) {
    final group = LeitnerBinChrome.groupForBin(
      binData.bin,
      graduationBin: graduationBin,
    );
    if (groups.isNotEmpty && groups.last.group == group) {
      groups[groups.length - 1] = (group: group, flex: groups.last.flex + 1);
    } else {
      groups.add((group: group, flex: 1));
    }
  }
  return groups;
}

String _leitnerGroupLabel(LeitnerBinGroup group, AppLocalizations l10n) {
  switch (group) {
    case LeitnerBinGroup.newCards:
      return l10n.learnBinGroupNew;
    case LeitnerBinGroup.learning:
      return l10n.learnBinGroupLearning;
    case LeitnerBinGroup.familiar:
      return l10n.learnBinGroupFamiliar;
    case LeitnerBinGroup.strong:
      return l10n.learnBinGroupStrong;
    case LeitnerBinGroup.mastered:
      return l10n.learnBinGroupMastered;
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
