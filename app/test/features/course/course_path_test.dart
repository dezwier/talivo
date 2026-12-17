import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:flutter_test/flutter_test.dart';

import 'course_fakes.dart';

List<CourseLevel> _levels(List<CourseStep> steps) => courseBoardLevels(courseBoard(steps));

List<CourseStop> _a1(List<CourseStep> steps) => CoursePath.of(_levels(steps)).stopsOf('A1');

/// A stop as `category:part:size`.
String _describe(CourseStop stop) => '${stop.category}:${stop.part}:${stop.cards.length}';

/// [count] cards of [category] from id (and step) [from].
List<CourseStep> _run(String category, int from, int count, {bool inDeck = false}) => [
      for (var id = from; id < from + count; id++)
        courseStep(id, category: category, inDeck: inDeck, bin: inDeck ? 1 : 0),
    ];

/// Three stops of three cards (`c0`, `c1`, `c2`), the third one added unless [thirdAdded] is false.
List<CourseStep> _nine({bool thirdAdded = true}) => [
      for (var id = 1; id <= 9; id++)
        courseStep(
          id,
          category: 'c${(id - 1) ~/ 3}',
          inDeck: id <= 6 || thirdAdded,
          bin: id <= 6 || thirdAdded ? 1 : 0,
        ),
    ];

void main() {
  group('lesson split', () {
    test('a stop\'s remaining cards in lessons of 3 or 4, never ending in 1 or 2', () {
      final table = {
        0: <int>[],
        1: [1],
        2: [2],
        3: [3],
        4: [4],
        5: [5],
        6: [3, 3],
        7: [4, 3],
        8: [4, 4],
        9: [3, 3, 3],
        10: [4, 3, 3],
        11: [4, 4, 3],
        12: [4, 4, 4],
        13: [4, 3, 3, 3],
        14: [4, 4, 3, 3],
      };
      for (final MapEntry(key: n, value: sizes) in table.entries) {
        expect(courseLessonSizes(n), sizes, reason: '$n cards');
      }
      for (var n = 6; n <= 40; n++) {
        final sizes = courseLessonSizes(n);
        expect(sizes.fold<int>(0, (a, b) => a + b), n);
        expect(sizes.every((size) => size == 3 || size == 4), isTrue, reason: '$n: $sizes');
      }
    });
  });

  group('grouping', () {
    test('an A1-like level: a stop per category up to 12, small ones joined; no practice stops', () {
      final stops = _a1(a1LikeSteps());
      expect(stops.map(_describe).toList(), [
        'introduction:0:4',
        'phonology:0:10',
        'pragmatics:0:8',
        'morphology:1:11',
        'morphology:2:11',
        'syntax:1:10',
        'morphology:3:11',
        'morphology:4:11',
        'syntax:2:9',
        'lexicon_semantics:0:6', // the two conversation cards joined the words before them
      ]);
      for (final stop in stops) {
        expect(stop.cards.length, greaterThanOrEqualTo(3), reason: _describe(stop));
        expect(stop.cards.length, lessThanOrEqualTo(courseStopMaxCards + 2));
      }
      // Every card is on exactly one stop.
      final ids = [for (final stop in stops) ...stop.cards.map((c) => c.id)];
      expect(ids.toSet(), hasLength(91));
      expect(ids, hasLength(91));
      expect([for (final stop in stops) stop.index], [for (var i = 0; i < stops.length; i++) i]);
    });

    test('a split category: balanced parts in step order; stops follow their first card\'s step', () {
      final stops = _a1(a1LikeSteps());
      final forms = stops.where((stop) => stop.category == 'morphology').toList();
      expect([for (final stop in forms) stop.cards.length], [11, 11, 11, 11]);
      expect(forms[1].cards.map((c) => c.id), [34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44]);
      final sentences = stops.where((stop) => stop.category == 'syntax').toList();
      expect([for (final stop in sentences) stop.cards.length], [10, 9]);
      for (var i = 1; i < stops.length; i++) {
        expect(stops[i].cards.first.step, greaterThan(stops[i - 1].cards.first.step));
      }
    });

    test('a category of 12 is one stop; of 13 two (7 + 6); of 25 three (9 + 8 + 8)', () {
      List<int> sizes(int count) => [
            for (final stop in _a1(_run('morphology', 1, count))) stop.cards.length,
          ];
      expect(sizes(12), [12]);
      expect(sizes(13), [7, 6]);
      expect(sizes(25), [9, 8, 8]);
      expect(sizes(1), [1], reason: 'a level of one card is one stop');
    });

    test('a category of 1 or 2 cards joins the stop before it, or after it when it comes first', () {
      final before = _a1([..._run('morphology', 1, 5), ..._run('syntax', 6, 2), ..._run('phonology', 8, 4)]);
      expect(before.map(_describe), ['morphology:0:7', 'phonology:0:4']);
      expect(before.first.cards.map((c) => c.id), [1, 2, 3, 4, 5, 6, 7]);

      final first = _a1([..._run('syntax', 1, 1), ..._run('morphology', 2, 5)]);
      expect(first.map(_describe), ['morphology:0:6'], reason: 'the bigger category names the stop');
      expect(first.first.cards.map((c) => c.id), [1, 2, 3, 4, 5, 6]);

      final smalls = _a1([..._run('syntax', 1, 2), ..._run('phonology', 3, 1)]);
      expect(smalls.map(_describe), ['syntax:0:3'], reason: 'small ones only: together');
    });

    test('a small category never makes a stop of more than 12: the stop after, or its own', () {
      final after = _a1([..._run('a', 1, 12), ..._run('b', 13, 2), ..._run('c', 15, 5)]);
      expect(after.map(_describe), ['a:0:12', 'c:0:7'], reason: 'b cannot join a (14): it joins c');
      expect(after[1].cards.map((c) => c.id), [13, 14, 15, 16, 17, 18, 19]);

      final alone = _a1([..._run('a', 1, 12), ..._run('b', 13, 2), ..._run('c', 15, 12)]);
      expect(alone.map(_describe), ['a:0:12', 'b:0:2', 'c:0:12'], reason: 'nowhere to go: on its own');

      final trailing = _a1([..._run('a', 1, 12), ..._run('d', 13, 2), ..._run('e', 15, 2)]);
      expect(trailing.map(_describe), ['a:0:12', 'd:0:4'], reason: 'two small ones after a full stop: together');

      for (final stop in [...after, ...alone, ...trailing]) {
        expect(stop.cards.length, lessThanOrEqualTo(courseStopMaxCards));
      }
    });

    test('each level has its own path; stop keys are unique', () {
      final path = CoursePath.of(_levels([
        ..._run('morphology', 1, 3),
        ..._run('syntax', 4, 3),
        courseStep(7, cefr: 'A2'),
      ]));
      expect(path.stopsOf('A1').map(_describe), ['morphology:0:3', 'syntax:0:3']);
      expect(path.stopsOf('A2').map(_describe), ['morphology:0:1']);
      final keys = [for (final cefr in ['A1', 'A2']) ...path.stopsOf(cefr).map((stop) => stop.key)];
      expect(keys.toSet(), hasLength(keys.length));
    });

    test('an empty level has no stops; an unknown level none either', () {
      expect(coursePathStops(const CourseLevel(cefr: 'A1', steps: [])), isEmpty);
      expect(CoursePath.of(const []).stopsOf('A1'), isEmpty);
      expect(CoursePath.of(const []).current, isNull);
    });
  });

  group('learn stops', () {
    test('done when every card with content is in the deck; current is the first with a new card', () {
      final steps = a1LikeSteps(
        progress: (id, category) => courseStep(
          id,
          category: category,
          inDeck: id <= 14 || id == 15 || id == 16,
          bin: id <= 14 ? 2 : (id <= 16 ? 1 : 0),
          hasCard: id != 3,
        ),
      );
      final path = CoursePath.of(_levels(steps));
      final stops = path.stopsOf('A1');
      expect(stops[0].isDone, isTrue, reason: 'card 3 is coming soon; the rest is in the deck');
      expect(stops[1].isDone, isTrue);
      expect(stops[2].isDone, isFalse);
      expect(path.current, same(stops[2]), reason: 'usage: two of eight in the deck');
      expect(stops[2].deckCount, 2);
      expect(path.newCardIds, [17, 18, 19], reason: 'six left: 3 + 3, New takes the first three');
    });

    test('New: the first lesson of what is left of the current stop, recomputed as cards are added', () {
      List<int> newIds(int added) => CoursePath.of(_levels([
            for (var id = 1; id <= 12; id++) courseStep(id, inDeck: id <= added, bin: id <= added ? 1 : 0),
          ])).newCardIds;
      expect(newIds(0), [1, 2, 3, 4], reason: '12 = 4 + 4 + 4');
      expect(newIds(2), [3, 4, 5, 6], reason: '10 left = 4 + 3 + 3');
      expect(newIds(6), [7, 8, 9], reason: '6 left = 3 + 3');
      expect(newIds(7), [8, 9, 10, 11, 12], reason: '5 left: one lesson of 5');
      expect(newIds(9), [10, 11, 12]);
      expect(newIds(12), isEmpty);
    });

    test('New takes only what is left of the current stop, skipping cards coming soon', () {
      final steps = [
        courseStep(1, inDeck: true, bin: 1),
        courseStep(2, hasCard: false),
        courseStep(3),
        ..._run('syntax', 4, 3),
      ];
      final path = CoursePath.of(_levels(steps));
      expect(path.current?.category, 'morphology');
      expect(path.newCardIds, [3]);
      final counts = CourseLessonCounts.of(_levels(steps));
      expect(counts.newCardIds, [3]);
      expect(counts.freshCount, 4, reason: 'the new cards of the whole course');
    });

    test('the current stop crosses levels: A1 all in the deck, A2 next', () {
      final path = CoursePath.of(_levels([
        courseStep(1, inDeck: true, bin: 1),
        courseStep(2, cefr: 'A2'),
      ]));
      expect(path.current?.cefr, 'A2');
      expect(path.newCardIds, [2]);
    });

    test('a level with only cards coming soon: every stop coming soon, no current, nothing new', () {
      final soon = [
        for (var id = 1; id <= 6; id++) courseStep(id, category: id <= 3 ? 'morphology' : 'syntax', hasCard: false),
      ];
      final levels = _levels(soon);
      final path = CoursePath.of(levels);
      final stops = path.stopsOf('A1');
      expect(stops.map(_describe), ['morphology:0:3', 'syntax:0:3']);
      expect(stops.every((stop) => stop.isComingSoon && !stop.isDone), isTrue);
      expect(path.current, isNull);
      expect(path.newCardIds, isEmpty);
      expect(CourseLessonCounts.of(levels).newBlocked, CourseNewBlocked.comingSoon);
    });
  });

  group('in order', () {
    test('a stop is current while it has new cards; every stop after it is locked, later levels too', () {
      final steps = [
        ..._nine(thirdAdded: false),
        ..._run('d', 10, 3),
        ..._run('f', 20, 3).map((step) => courseStep(step.id, category: 'f', cefr: 'A2')),
      ];
      final path = CoursePath.of(_levels(steps));
      final stops = path.stopsOf('A1');
      expect(stops.map(_describe), ['c0:0:3', 'c1:0:3', 'c2:0:3', 'd:0:3']);
      expect(path.current, same(stops[2]));
      expect(path.newCardIds, [7, 8, 9]);
      expect([for (final stop in stops) path.isLocked(stop)], [false, false, false, true]);
      expect([for (final stop in path.stopsOf('A2')) path.isLocked(stop)], [true]);
    });

    test('once a stop is done the next one is current: nothing waits between them', () {
      final path = CoursePath.of(_levels([..._nine(), ..._run('d', 10, 3), ..._run('e', 13, 3)]));
      final stops = path.stopsOf('A1');
      expect(path.current, same(stops[3]));
      expect(path.newCardIds, [10, 11, 12]);
      final counts = CourseLessonCounts.of(_levels([..._nine(), ..._run('d', 10, 3)]));
      expect(counts.canLearn, isTrue);
      expect(counts.newBlocked, isNull);
    });

    test('a stop whose cards are all coming soon is skipped: never current, never in the way', () {
      final path = CoursePath.of(_levels([
        ..._run('a', 1, 3, inDeck: true),
        for (var id = 4; id <= 6; id++) courseStep(id, category: 'b', hasCard: false),
        ..._run('c', 7, 3, inDeck: true),
      ]));
      final stops = path.stopsOf('A1');
      expect(stops.map(_describe), ['a:0:3', 'b:0:3', 'c:0:3']);
      expect(path.current, isNull, reason: 'b is coming soon, a and c are done');
      expect([for (final stop in stops) path.isLocked(stop)], everyElement(isFalse));

      final onlySoon = CoursePath.of(_levels([
        for (var id = 1; id <= 6; id++) courseStep(id, category: 'c${id ~/ 4}', hasCard: false),
      ]));
      expect(onlySoon.current, isNull);
      expect([for (final stop in onlySoon.stopsOf('A1')) onlySoon.isLocked(stop)], everyElement(isFalse));
    });

    test('everything done: no current, nothing locked', () {
      final path = CoursePath.of(_levels(_nine()));
      expect(path.current, isNull);
      expect(path.stopsOf('A1').every((stop) => stop.isDone && !path.isLocked(stop)), isTrue);
      expect(CourseLessonCounts.of(_levels(_nine())).newBlocked, CourseNewBlocked.allInDeck);
    });
  });

  test('a card made later in a finished stop pulls the learner back to it', () {
    final before = CoursePath.of(_levels([
      courseStep(1, inDeck: true, bin: 1),
      courseStep(2, hasCard: false),
      courseStep(3, inDeck: true, bin: 1),
      ..._run('syntax', 4, 3),
    ]));
    expect(before.current?.category, 'syntax');
    final after = CoursePath.of(_levels([
      courseStep(1, inDeck: true, bin: 1),
      courseStep(2),
      courseStep(3, inDeck: true, bin: 1),
      ..._run('syntax', 4, 3),
    ]));
    expect(after.stopsOf('A1').first.isDone, isFalse);
    expect(after.current?.category, 'morphology');
    expect(after.newCardIds, [2]);
  });
}
