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

CoursePath _board(List<CourseStep> steps) => CoursePath.of(courseBoardLevels(courseBoard(steps)));

void main() {
  test('the strip is on the current stop, in its level', () {
    final path = _board([..._stops('A1', 2, done: true), ..._stops('A2', 7, firstId: 100)]);
    final strip = courseStripWindow(path)!;
    expect(strip.cefr, 'A2');
    expect(strip.window.items[strip.window.hereIndex].key, path.current!.key);
    expect(strip.window.position, 1);
    expect(strip.window.total, path.stopsOf('A2').length);
  });

  test('whole course done: the last stops of the last level, none current', () {
    final path = _board([..._stops('A1', 2, done: true), ..._stops('A2', 2, firstId: 100, done: true)]);
    expect(path.current, isNull);
    final strip = courseStripWindow(path)!;
    expect(strip.cefr, 'A2');
    expect(strip.window.hereIndex, -1);
    expect(strip.window.items.last.key, path.stopsOf('A2').last.key);
    expect(strip.window.position, strip.window.total);
  });

  test('every made card done, later cards coming soon: the last done stops, not the coming soon', () {
    final path = _board([
      ..._stops('A1', 3, done: true),
      ...[for (final step in _stops('A2', 3, firstId: 100)) courseStep(step.id, cefr: 'A2', category: step.category, hasCard: false)],
    ]);
    expect(path.current, isNull);
    final strip = courseStripWindow(path)!;
    expect(strip.cefr, 'A1', reason: 'the level the learner finished, not the coming-soon one');
    expect(strip.window.hereIndex, -1);
    expect(strip.window.items.every((stop) => stop.isDone), isTrue);
    expect(strip.window.items.last.key, path.stopsOf('A1').lastWhere((s) => !s.isComingSoon).key);
  });

  test('no levels: no strip', () {
    final path = _board(const []);
    expect(courseStripWindow(path), isNull);
  });

  test('a card in a stop after the current one is locked', () {
    final path = _board([..._stops('A1', 2, done: true), ..._stops('A1', 3, firstId: 50)]);
    final current = path.current!;
    final later = path.stopsOf('A1').firstWhere((s) => !s.isPractice && path.isLocked(s));
    expect(path.isCardLocked(later.cards.first.id), isTrue);
    expect(path.isCardLocked(current.cards.first.id), isFalse);
    expect(path.isCardLocked(1), isFalse, reason: 'a done stop');
    expect(path.isCardLocked(999), isFalse, reason: 'not on the board');
  });
}
