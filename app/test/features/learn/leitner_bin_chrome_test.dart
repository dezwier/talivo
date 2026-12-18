import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';

void main() {
  test('visualCardCount caps at 100 and stackStripeCount adds tuck', () {
    expect(LeitnerBinChrome.visualCardCount(0), 0);
    expect(LeitnerBinChrome.stackStripeCount(0), 0);
    expect(LeitnerBinChrome.visualCardCount(2), 2);
    expect(LeitnerBinChrome.stackStripeCount(2), 4);
    expect(LeitnerBinChrome.visualCardCount(4), 4);
    expect(LeitnerBinChrome.stackStripeCount(4), 6);
    expect(LeitnerBinChrome.visualCardCount(150), 100);
    expect(LeitnerBinChrome.stackStripeCount(150), 102);
  });

  test('splitNewBinCounts keeps a single column at or below 100', () {
    expect(LeitnerBinChrome.splitNewBinCounts(0), [0]);
    expect(LeitnerBinChrome.splitNewBinCounts(100), [100]);
  });

  test('splitNewBinCounts splits above 100 into two New columns', () {
    expect(LeitnerBinChrome.splitNewBinCounts(101), [100, 1]);
    expect(LeitnerBinChrome.splitNewBinCounts(237), [100, 137]);
  });

  test('groupForBin maps the bins to new, three named bands, then mastered', () {
    expect(
      LeitnerBinChrome.groupForBin(0, graduationBin: 8),
      LeitnerBinGroup.newCards,
    );
    expect(
      LeitnerBinChrome.groupForBin(2, graduationBin: 8),
      LeitnerBinGroup.learning,
    );
    expect(
      LeitnerBinChrome.groupForBin(5, graduationBin: 8),
      LeitnerBinGroup.familiar,
    );
    expect(
      LeitnerBinChrome.groupForBin(6, graduationBin: 8),
      LeitnerBinGroup.strong,
    );
    expect(
      LeitnerBinChrome.groupForBin(8, graduationBin: 8),
      LeitnerBinGroup.mastered,
    );
  });

  test('new is green, graduated gold, and the bins between one blue that deepens bin by bin', () {
    expect(LeitnerBinChrome.fillForBin(0, graduationBin: 8), LeitnerBinChrome.newGreen);
    expect(LeitnerBinChrome.fillForBin(8, graduationBin: 8), LeitnerBinChrome.masteredGold);
    expect(LeitnerBinChrome.fillForBin(1, graduationBin: 8), LeitnerBinChrome.learningBlue);
    expect(LeitnerBinChrome.fillForBin(7, graduationBin: 8), LeitnerBinChrome.strongBlue);
    final blues = [for (var bin = 1; bin < 8; bin++) LeitnerBinChrome.fillForBin(bin, graduationBin: 8)];
    for (var i = 1; i < blues.length; i++) {
      expect(blues[i].computeLuminance(), lessThan(blues[i - 1].computeLuminance()), reason: 'bin ${i + 1} deeper');
    }
  });

  test('every in-progress blue reads on a white card and carries white digits (3:1 at least)', () {
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance(), b.computeLuminance());
      return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
    }

    for (var bin = 1; bin < 8; bin++) {
      expect(contrast(LeitnerBinChrome.fillForBin(bin, graduationBin: 8), Colors.white), greaterThanOrEqualTo(3),
          reason: 'bin $bin');
    }
    expect(contrast(LeitnerBinChrome.groupInk(LeitnerBinGroup.mastered, Brightness.light), Colors.white),
        greaterThanOrEqualTo(3),
        reason: 'the Mastered label on a light card');
  });

  test('axis-badge digits are white on every bin fill', () {
    expect(LeitnerBinChrome.onFill, Colors.white);
  });
}
