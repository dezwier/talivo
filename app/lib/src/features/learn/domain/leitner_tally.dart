import 'package:archipelago/src/features/profile/domain/statistics.dart';

/// Any kind of card counted into Leitner bins, for the bins chart: word cards, theory cards, or
/// whatever else is learned with cards. [binOf] is a card's bin (0: not learned yet), [isDue]
/// whether it waits for a review now. Every bin from 0 to the graduation bin is there, empty or
/// not; a card past it widens them.
LeitnerDistribution leitnerTally<T>(
  Iterable<T> cards, {
  required int Function(T card) binOf,
  required bool Function(T card) isDue,
  required String languageCode,
  LeitnerSettings settings = const LeitnerSettings(),
}) {
  final counts = <int, int>{};
  final due = <int, int>{};
  for (final card in cards) {
    final bin = binOf(card) < 0 ? 0 : binOf(card);
    counts[bin] = (counts[bin] ?? 0) + 1;
    if (isDue(card)) due[bin] = (due[bin] ?? 0) + 1;
  }
  return LeitnerDistribution(
    languageCode: languageCode,
    distribution: [
      for (final MapEntry(key: bin, value: count) in counts.entries)
        LeitnerBinData(bin: bin, count: count, countDue: due[bin] ?? 0, countNotDue: count - (due[bin] ?? 0)),
    ],
    newConceptsCount: counts[0] ?? 0,
    graduationBin: settings.graduationBin,
    reviewIntervalsHours: settings.reviewIntervalsHours,
    reviewIntervalBin8PlusHours: settings.reviewIntervalBin8PlusHours,
  ).withAllBins();
}
