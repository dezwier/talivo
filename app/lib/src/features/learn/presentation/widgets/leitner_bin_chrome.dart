import 'package:flutter/material.dart';

/// Visual grouping and colors for Leitner chart bins.
class LeitnerBinChrome {
  LeitnerBinChrome._();

  static const newSplitThreshold = 100;

  static const newGreen = Color(0xFF6B8E5A);
  static const learningBlue = Color(0xFFB7D9EA);
  static const familiarBlue = Color(0xFF6BA8C4);
  static const strongBlue = Color(0xFF3A7A9C);
  static const masteredGold = Color.fromARGB(255, 223, 175, 17);
  static const dueOrange = Color.fromARGB(255, 255, 199, 94);
  static const maxVisualCardsPerBin = 100;
  static const minVisualScaleCards = 50;
  static const tuckStripes = 2;

  static int visualCardCount(int count) {
    if (count <= 0) return 0;
    return count > maxVisualCardsPerBin ? maxVisualCardsPerBin : count;
  }

  /// Counted stripes plus a short tuck that sits behind the digit badges.
  static int stackStripeCount(int count) {
    final visual = visualCardCount(count);
    if (visual == 0) return 0;
    return visual + tuckStripes;
  }

  /// When the new pile is over [newSplitThreshold], show two New columns.
  static List<int> splitNewBinCounts(int newCount) {
    if (newCount <= newSplitThreshold) return [newCount];
    return [newSplitThreshold, newCount - newSplitThreshold];
  }

  static LeitnerBinGroup groupForBin(int bin, {required int graduationBin}) {
    if (bin <= 0) return LeitnerBinGroup.newCards;
    if (bin >= graduationBin) return LeitnerBinGroup.mastered;
    if (bin <= 3) return LeitnerBinGroup.learning;
    if (bin <= 5) return LeitnerBinGroup.familiar;
    return LeitnerBinGroup.strong;
  }

  static Color fillForBin(int bin, {required int graduationBin}) {
    switch (groupForBin(bin, graduationBin: graduationBin)) {
      case LeitnerBinGroup.newCards:
        return newGreen;
      case LeitnerBinGroup.learning:
        return learningBlue;
      case LeitnerBinGroup.familiar:
        return familiarBlue;
      case LeitnerBinGroup.strong:
        return strongBlue;
      case LeitnerBinGroup.mastered:
        return masteredGold;
    }
  }

  /// Ring separating an axis badge from the chart behind it.
  ///
  /// Dark mode lifts off `surface`, which is near-black here and would leave
  /// the badge sitting in a hole rather than on a ring.
  static Color axisBadgeRing(ColorScheme scheme) {
    return scheme.brightness == Brightness.dark
        ? scheme.surfaceContainerHighest
        : Colors.white.withValues(alpha: 0.94);
  }

  /// Digit ink for a bin fill.
  ///
  /// The bin palette spans pale blue to deep blue, so the digit has to follow
  /// the fill: white disappears on [learningBlue] and [masteredGold]. The
  /// cutoff is where white and dark ink give equal contrast.
  static Color onFill(Color fill) {
    return fill.computeLuminance() > 0.2
        ? const Color(0xFF1C1B1F)
        : Colors.white;
  }

  static Color fillForGroup(LeitnerBinGroup group) {
    switch (group) {
      case LeitnerBinGroup.newCards:
        return newGreen;
      case LeitnerBinGroup.learning:
        return learningBlue;
      case LeitnerBinGroup.familiar:
        return familiarBlue;
      case LeitnerBinGroup.strong:
        return strongBlue;
      case LeitnerBinGroup.mastered:
        return masteredGold;
    }
  }
}

enum LeitnerBinGroup { newCards, learning, familiar, strong, mastered }
