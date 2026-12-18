import 'package:flutter/material.dart';

/// Visual grouping and colors for Leitner chart bins.
class LeitnerBinChrome {
  LeitnerBinChrome._();

  static const newSplitThreshold = 100;

  /// New cards: green. Cards in progress: one blue that deepens bin by bin, from [learningBlue]
  /// (the first bin) to [strongBlue] (the last before graduation); both carry white digits and
  /// read on a white card as on a dark one. Graduated: gold.
  static const newGreen = Color(0xFF6B8E5A);
  static const learningBlue = Color(0xFF5B9BC4);
  static const familiarBlue = Color(0xFF4582A9);
  static const strongBlue = Color(0xFF2F6A8E);
  static const masteredGold = Color.fromARGB(255, 223, 175, 17);

  /// The gold of text on a light card: the fill's gold is too faint there.
  static const masteredGoldInk = Color(0xFF9A780A);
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
      case LeitnerBinGroup.mastered:
        return masteredGold;
      case LeitnerBinGroup.learning:
      case LeitnerBinGroup.familiar:
      case LeitnerBinGroup.strong:
        return progressBlue(bin, graduationBin: graduationBin);
    }
  }

  /// The blue of an in-progress [bin]: [learningBlue] in bin 1, deepening evenly to [strongBlue] in
  /// the last bin before [graduationBin].
  static Color progressBlue(int bin, {required int graduationBin}) {
    final last = graduationBin - 1;
    if (last <= 1) return learningBlue;
    final t = ((bin - 1) / (last - 1)).clamp(0.0, 1.0);
    return Color.lerp(learningBlue, strongBlue, t)!;
  }

  /// The colour of a group's name over the chart: its fill, made to read as text on the card
  /// (gold darkened on a light card, every colour lifted on a dark one).
  static Color groupInk(LeitnerBinGroup group, Brightness brightness) {
    final fill = fillForGroup(group);
    if (brightness == Brightness.dark) {
      return group == LeitnerBinGroup.mastered ? fill : Color.lerp(fill, Colors.white, 0.3)!;
    }
    return group == LeitnerBinGroup.mastered ? masteredGoldInk : fill;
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

  /// Digit ink on axis-badge fills. White in both themes.
  static const Color onFill = Colors.white;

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
