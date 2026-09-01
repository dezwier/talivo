import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';

void main() {
  test('splitNewBinCounts keeps a single column at or below 100', () {
    expect(LeitnerBinChrome.splitNewBinCounts(0), [0]);
    expect(LeitnerBinChrome.splitNewBinCounts(100), [100]);
  });

  test('splitNewBinCounts splits above 100 into two New columns', () {
    expect(LeitnerBinChrome.splitNewBinCounts(101), [100, 1]);
    expect(LeitnerBinChrome.splitNewBinCounts(237), [100, 137]);
  });

  test('groupForBin maps learning bands to three blues then gold', () {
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
    expect(
      LeitnerBinChrome.fillForBin(1, graduationBin: 8),
      LeitnerBinChrome.learningBlue,
    );
    expect(
      LeitnerBinChrome.fillForBin(4, graduationBin: 8),
      LeitnerBinChrome.familiarBlue,
    );
    expect(
      LeitnerBinChrome.fillForBin(7, graduationBin: 8),
      LeitnerBinChrome.strongBlue,
    );
  });
}
