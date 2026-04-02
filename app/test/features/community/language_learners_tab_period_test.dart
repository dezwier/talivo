import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/common_widgets/time_frame_selector.dart';
import 'package:archipelago/src/features/community/presentation/widgets/language_learners_tab_period.dart';

void main() {
  group('languageLearnersMinPeriodOffset', () {
    test('year frame returns difference from 2025 for now in 2026', () {
      final now = DateTime.utc(2026, 6, 15);
      expect(
        languageLearnersMinPeriodOffset(TimeFrame.year, now),
        2025 - 2026,
      );
    });
  });

  group('languageLearnersIsBeforeEarliestPeriod', () {
    test('December 2025 is allowed', () {
      expect(languageLearnersIsBeforeEarliestPeriod(DateTime.utc(2025, 12, 1)), false);
    });
    test('November 2025 is before earliest', () {
      expect(languageLearnersIsBeforeEarliestPeriod(DateTime.utc(2025, 11, 30)), true);
    });
  });
}
