import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/course_strip.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

import 'course_fakes.dart';

/// [categories] learn stops of three cards each, in order, at [cefr]; ids from [firstId].
List<CourseStep> _stops(String cefr, int categories, {int firstId = 1, bool done = false}) => [
      for (var c = 0; c < categories; c++)
        for (var i = 0; i < 3; i++)
          courseStep(firstId + c * 3 + i,
              cefr: cefr, category: 'cat$c', inDeck: done, bin: done ? 1 : 0, practiced: done),
    ];

(List<CourseLevel>, CoursePath) _board(List<CourseStep> steps) {
  final levels = courseBoardLevels(courseBoard(steps));
  return (levels, CoursePath.of(levels));
}

void main() {
  test('the strip is on the current stop, in its level', () {
    final (levels, path) = _board([..._stops('A1', 2, done: true), ..._stops('A2', 7, firstId: 100)]);
    final strip = courseStripWindow(path, levels)!;
    expect(strip.cefr, 'A2');
    expect(strip.window.items[strip.window.hereIndex].key, path.current!.key);
    expect(strip.window.position, 1);
    expect(strip.window.total, path.stopsOf('A2').length);
  });

  test('whole course done: the last stops of the last level, none current', () {
    final (levels, path) = _board([..._stops('A1', 2, done: true), ..._stops('A2', 2, firstId: 100, done: true)]);
    expect(path.current, isNull);
    final strip = courseStripWindow(path, levels)!;
    expect(strip.cefr, 'A2');
    expect(strip.window.hereIndex, -1);
    expect(strip.window.items.last.key, path.stopsOf('A2').last.key);
    expect(strip.window.position, strip.window.total);
  });

  test('no levels: no strip', () {
    final (levels, path) = _board(const []);
    expect(courseStripWindow(path, levels), isNull);
  });

  test('a card in a stop after the current one is locked', () {
    final (_, path) = _board([..._stops('A1', 2, done: true), ..._stops('A1', 3, firstId: 50)]);
    final current = path.current!;
    final later = path.stopsOf('A1').firstWhere((s) => !s.isPractice && path.isLocked(s));
    expect(path.isCardLocked(later.cards.first.id), isTrue);
    expect(path.isCardLocked(current.cards.first.id), isFalse);
    expect(path.isCardLocked(1), isFalse, reason: 'a done stop');
    expect(path.isCardLocked(999), isFalse, reason: 'not on the board');
  });
}
