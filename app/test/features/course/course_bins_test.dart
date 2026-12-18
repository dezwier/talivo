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

  test('New holds only the cards the path opens: a locked stop\'s new cards wait', () {
    // A1: sounds (1-3, the current stop: card 1 learned) then forms (4-6, locked; card 6 already
    // in a bin from before, so it stays in its bin)
    final board = courseBoard([
      courseStep(1, category: 'phonology', inDeck: true, bin: 1),
      courseStep(2, category: 'phonology'),
      courseStep(3, category: 'phonology'),
      courseStep(4, category: 'morphology'),
      courseStep(5, category: 'morphology'),
      courseStep(6, category: 'morphology', inDeck: true, bin: 2),
    ]);
    final d = courseLeitnerDistribution(board);
    expect([for (final b in d.distribution) b.count], [2, 1, 1, 0, 0, 0, 0, 0, 0]);
    expect([for (final s in courseBinCards(board, 0)) s.id], [2, 3]);
    // once the sounds are learned, the forms open
    final next = courseBoard([
      for (final id in [1, 2, 3]) courseStep(id, category: 'phonology', inDeck: true, bin: 1),
      courseStep(4, category: 'morphology'),
      courseStep(5, category: 'morphology'),
      courseStep(6, category: 'morphology', inDeck: true, bin: 2),
    ]);
    expect([for (final s in courseBinCards(next, 0)) s.id], [4, 5]);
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
