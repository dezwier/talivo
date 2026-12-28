import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_deck.dart';

import 'course_fakes.dart';

void main() {
  // Categories of 3 or more cards.
  test('the learned cards and those open to learn now, a chapter per level and topic in path order', () {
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

    expect([for (final g in groups) g.category], ['introduction', 'phonology', 'syntax']);
    expect([for (final g in groups) g.cefr], ['A1', 'A1', 'A2']);
    expect([for (final g in groups) [for (final c in g.cards) c.id]], [
      [1, 2, 9], // 9 is new in the current stop
      [3], // 4 waits: its stop comes after the current one
      [20],
    ]);
  });

  test('a split topic\'s parts are one chapter, at its first part\'s place', () {
    // 13 forms cards split into two stops (7 + 6) around a sounds stop.
    final board = courseBoard([
      for (var i = 1; i <= 7; i++) courseStep(i, category: 'morphology', inDeck: true),
      for (var i = 8; i <= 10; i++) courseStep(i, category: 'phonology', inDeck: true),
      for (var i = 11; i <= 16; i++) courseStep(i, category: 'morphology', inDeck: i == 16),
    ]);
    final levels = courseBoardLevels(board);
    final path = CoursePath.of(levels);
    expect(path.stopsOf('A1').map((s) => s.category), ['morphology', 'phonology', 'morphology']);
    final groups = theoryDeckGroups(levels, path);
    expect([for (final g in groups) g.category], ['morphology', 'phonology']);
    // The second part is the current stop: its new cards show too.
    expect([for (final c in groups.first.cards) c.id], [1, 2, 3, 4, 5, 6, 7, 11, 12, 13, 14, 15, 16]);
    expect(groups.first.holds(path.stopsOf('A1').last), isTrue);
  });

  test('nothing learned: the first stop\'s cards alone', () {
    final levels = courseBoardLevels(courseBoard([
      for (var i = 1; i <= 3; i++) courseStep(i, category: 'introduction'),
      for (var i = 4; i <= 6; i++) courseStep(i, category: 'phonology'),
    ]));
    final groups = theoryDeckGroups(levels, CoursePath.of(levels));
    expect([for (final g in groups) [for (final c in g.cards) c.id]], [[1, 2, 3]]);
  });

  test('no card made yet, or all that is left takes Premium: nothing beyond the learned', () {
    var levels = courseBoardLevels(courseBoard([for (var i = 1; i <= 3; i++) courseStep(i, hasCard: false)]));
    expect(theoryDeckGroups(levels, CoursePath.of(levels)), isEmpty);
    levels = courseBoardLevels(courseBoard([
      courseStep(1, inDeck: true),
      courseStep(2, locked: true),
      courseStep(3, locked: true),
    ]));
    final groups = theoryDeckGroups(levels, CoursePath.of(levels));
    expect([for (final c in groups.single.cards) c.id], [1]);
  });
}
