import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/course/domain/course_bins.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

import 'course_fakes.dart';

void main() {
  test("the made cards per bin, with the board's settings", () {
    const leitner = LeitnerSettings(graduationBin: 5, reviewIntervalsHours: [1, 2, 3, 4, 5, 6, 7], reviewIntervalBin8PlusHours: 99);
    final d = courseLeitnerDistribution(courseBoard([
      courseStep(1),
      courseStep(2, inDeck: true, bin: 2, due: true),
      courseStep(3, inDeck: true, bin: 2),
      courseStep(4, hasCard: false),
    ], leitner: leitner));
    expect([for (final b in d.distribution) b.count], [1, 0, 2, 0, 0, 0], reason: 'a card coming soon is in no bin');
    expect(d.distribution[2].countDue, 1);
    expect(d.newConceptsCount, 1);
    expect(d.settings, leitner);
    expect(d.languageCode, 'it');
  });

  test('a bin lists its made cards in step order', () {
    final board = courseBoard([
      courseStep(3, inDeck: true, bin: 1),
      courseStep(1, inDeck: true, bin: 1),
      courseStep(2, hasCard: false, bin: 1),
      courseStep(4),
    ]);
    expect([for (final s in courseBinCards(board, 1)) s.id], [1, 3]);
    expect([for (final s in courseBinCards(board, 0)) s.id], [4]);
  });

  test('the board reads the Leitner settings, the defaults from an API without them', () {
    final board = CourseBoard.fromJson(const {
      'native_language': 'en',
      'learning_language': 'it',
      'steps': [],
      'graduation_bin': 6,
      'review_intervals_hours': [2, 4],
      'review_interval_bin_8_plus_hours': 50,
    });
    expect(board.leitner, const LeitnerSettings(graduationBin: 6, reviewIntervalsHours: [2, 4], reviewIntervalBin8PlusHours: 50));
    final old = CourseBoard.fromJson(const {'native_language': 'en', 'learning_language': 'it', 'steps': []});
    expect(old.leitner, const LeitnerSettings());
    expect(courseLeitnerDistribution(old).graduationBin, 8);
  });
}
