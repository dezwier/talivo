import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/leitner_tally.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

typedef _Card = ({int bin, bool due});

void main() {
  group('leitnerTally', () {
    LeitnerDistribution tally(List<_Card> cards, {LeitnerSettings settings = const LeitnerSettings()}) =>
        leitnerTally<_Card>(cards, binOf: (c) => c.bin, isDue: (c) => c.due, languageCode: 'it', settings: settings);

    test('counts any cards per bin, due apart, every bin up to graduation', () {
      final d = tally([
        (bin: 0, due: false),
        (bin: 2, due: true),
        (bin: 2, due: false),
      ], settings: const LeitnerSettings(graduationBin: 5));
      expect([for (final b in d.distribution) b.bin], [0, 1, 2, 3, 4, 5]);
      expect([for (final b in d.distribution) b.count], [1, 0, 2, 0, 0, 0]);
      expect((d.distribution[2].countDue, d.distribution[2].countNotDue), (1, 1));
      expect(d.newConceptsCount, 1, reason: 'bin 0 holds the cards not learned yet');
      expect(d.languageCode, 'it');
      expect(d.graduationBin, 5);
    });

    test('a card past graduation widens the bins', () {
      final d = tally([(bin: 10, due: false)]);
      expect(d.distribution.length, 11);
      expect(d.distribution.last.count, 1);
    });

    test('no cards: the empty bins', () {
      final d = tally(const []);
      expect([for (final b in d.distribution) b.count], List.filled(9, 0));
      expect(d.newConceptsCount, 0);
    });

    test('the settings travel with the tally', () {
      const settings = LeitnerSettings(graduationBin: 6, reviewIntervalsHours: [1, 2], reviewIntervalBin8PlusHours: 9);
      final d = tally(const [], settings: settings);
      expect(d.settings, settings);
      expect(d.reviewIntervalsHours, [1, 2]);
      expect(d.reviewIntervalBin8PlusHours, 9);
    });
  });

  group('LeitnerSettings', () {
    test('from JSON, a missing value is the default', () {
      final s = LeitnerSettings.fromJson(const {'graduation_bin': 6});
      expect(s.graduationBin, 6);
      expect(s.reviewIntervalsHours, [3, 12, 24, 48, 96, 168, 336]);
      expect(s.reviewIntervalBin8PlusHours, 672);
      expect(LeitnerSettings.fromJson(const {}), const LeitnerSettings());
    });

    test('review interval per bin: direct up to 7, then bin 8 and its gap', () {
      const s = LeitnerSettings();
      expect([for (final bin in [0, 1, 2, 7, 8, 9]) s.reviewIntervalHoursForBin(bin)], [3, 3, 12, 336, 672, 1008]);
    });
  });
}
