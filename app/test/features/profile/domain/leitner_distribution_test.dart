import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/domain/statistics.dart';

void main() {
  test('allBins fills bins 0 up to the graduation bin', () {
    final distribution = LeitnerDistribution(
      languageCode: 'nl',
      graduationBin: 4,
      distribution: [LeitnerBinData(bin: 2, count: 5, countDue: 1)],
    );

    final bins = distribution.allBins;

    expect(bins.map((d) => d.bin), [0, 1, 2, 3, 4]);
    expect(bins.map((d) => d.count), [0, 0, 5, 0, 0]);
    expect(bins[2].countDue, 1);
  });

  test('allBins extends past the graduation bin to the highest bin present', () {
    final distribution = LeitnerDistribution(
      languageCode: 'nl',
      graduationBin: 2,
      distribution: [LeitnerBinData(bin: 5, count: 3)],
    );

    expect(distribution.allBins.map((d) => d.bin), [0, 1, 2, 3, 4, 5]);
  });

  test('withAllBins keeps the other fields', () {
    final distribution = LeitnerDistribution(
      languageCode: 'lt',
      graduationBin: 3,
      newConceptsCount: 7,
      reviewIntervalsHours: const [1, 2],
      reviewIntervalBin8PlusHours: 9,
      distribution: const [],
    ).withAllBins();

    expect(distribution.distribution.length, 4);
    expect(distribution.languageCode, 'lt');
    expect(distribution.newConceptsCount, 7);
    expect(distribution.reviewIntervalsHours, [1, 2]);
    expect(distribution.reviewIntervalBin8PlusHours, 9);
  });
}
