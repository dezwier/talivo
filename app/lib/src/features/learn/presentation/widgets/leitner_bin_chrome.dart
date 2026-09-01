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
