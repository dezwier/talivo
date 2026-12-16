import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_deck.dart';

import 'course_fakes.dart';

void main() {
  // Categories of 3 or more cards: a smaller one would join a neighbouring stop.
  test('the learned cards, grouped by learn stop in path order, level by level', () {
    final board = courseBoard([
      courseStep(1, category: 'introduction', inDeck: true, bin: 2),
      courseStep(2, category: 'introduction', graduated: true, bin: 8),
      courseStep(9, category: 'introduction', step: 2),
      courseStep(3, category: 'phonology', inDeck: true, bin: 1),
      courseStep(4, category: 'phonology'),
      courseStep(5, category: 'phonology', hasCard: false),
      courseStep(6, category: 'morphology'),
      courseStep(7, category: 'morphology'),
      courseStep(8, category: 'morphology'),
      courseStep(20, cefr: 'A2', category: 'syntax', inDeck: true, bin: 3, step: 1),
      courseStep(21, cefr: 'A2', category: 'syntax', step: 2),
      courseStep(22, cefr: 'A2', category: 'syntax', step: 3),
    ]);
    final levels = courseBoardLevels(board);
    final groups = theoryDeckGroups(levels, CoursePath.of(levels));

    expect([for (final g in groups) g.stop.category], ['introduction', 'phonology', 'syntax']);
    expect([for (final g in groups) g.cefr], ['A1', 'A1', 'A2']);
    expect([for (final g in groups) [for (final c in g.cards) c.id]], [
      [1, 2],
      [3],
      [20],
    ]);
    expect(groups.every((g) => !g.stop.isPractice), isTrue);
  });

  test('nothing learned: no group', () {
    final levels = courseBoardLevels(courseBoard([courseStep(1), courseStep(2), courseStep(3)]));
    expect(theoryDeckGroups(levels, CoursePath.of(levels)), isEmpty);
  });
}
