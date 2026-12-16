import 'dart:math';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:flutter_test/flutter_test.dart';

import 'course_fakes.dart';

List<CourseLevel> _levels(List<CourseStep> steps) => courseBoardLevels(courseBoard(steps));

List<CourseStop> _a1(List<CourseStep> steps) => CoursePath.of(_levels(steps)).stopsOf('A1');

/// A stop as `category:part:size`, a practice stop as `P:size`.
String _describe(CourseStop stop) =>
    stop.isPractice ? 'P:${stop.cards.length}' : '${stop.category}:${stop.part}:${stop.cards.length}';

/// [count] cards of [category] from id (and step) [from].
List<CourseStep> _run(String category, int from, int count, {bool inDeck = false, bool practiced = false}) => [
      for (var id = from; id < from + count; id++)
        courseStep(id, category: category, inDeck: inDeck, bin: inDeck ? 1 : 0, practiced: practiced),
    ];

/// Three stops of three cards (`c0`, `c1`, `c2`), the third one added unless [thirdAdded] is false.
List<CourseStep> _nine({bool thirdAdded = true, Set<int> practiced = const {}, int bin = 1}) => [
      for (var id = 1; id <= 9; id++)
        courseStep(
          id,
          category: 'c${(id - 1) ~/ 3}',
          inDeck: id <= 6 || thirdAdded,
          bin: id <= 6 || thirdAdded ? bin : 0,
          practiced: practiced.contains(id),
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

  group('practice runs', () {
    test('learn stops in runs of 2 or 3, each followed by its practice; never a run of 1 from 2 stops', () {
      final table = {
        0: <int>[],
        1: [1],
        2: [2],
        3: [3],
        4: [2, 2],
        5: [3, 2],
        6: [3, 3],
        7: [3, 2, 2],
        8: [3, 3, 2],
        9: [3, 3, 3],
        10: [3, 3, 2, 2],
      };
      for (final MapEntry(key: n, value: runs) in table.entries) {
        expect(coursePracticeRuns(n), runs, reason: '$n learn stops');
      }
      for (var n = 2; n <= 40; n++) {
        final runs = coursePracticeRuns(n);
        expect(runs.fold<int>(0, (a, b) => a + b), n);
        expect(runs.every((run) => run == 2 || run == 3), isTrue, reason: '$n: $runs');
      }
    });

    test('on the path: 2 to 10 learn stops of 3 cards, 2 or 3 of them between practices', () {
      for (var n = 1; n <= 10; n++) {
        final stops = _a1([for (var i = 0; i < n; i++) ..._run('c$i', 1 + 3 * i, 3)]);
        final between = <int>[];
        var learn = 0;
        for (final stop in stops) {
          if (stop.isPractice) {
            between.add(learn);
            expect(stop.learnStops, hasLength(learn));
            expect(stop.cards, hasLength(3 * learn), reason: 'its run\'s cards, no cap');
            learn = 0;
          } else {
            learn++;
          }
        }
        expect(learn, 0, reason: 'a practice ends the level');
        expect(between, coursePracticeRuns(n), reason: '$n learn stops');
      }
    });
  });

  group('grouping', () {
    test('an A1-like level: a stop per category up to 12, small ones joined, a practice after 2 or 3 stops', () {
      final stops = _a1(a1LikeSteps());
      expect(stops.map(_describe).toList(), [
        'introduction:0:4',
        'phonology:0:10',
        'pragmatics:0:8',
        'P:22',
        'morphology:1:11',
        'morphology:2:11',
        'syntax:1:10',
        'P:32',
        'morphology:3:11',
        'morphology:4:11',
        'P:22',
        'syntax:2:9',
        'lexicon_semantics:0:6', // the two conversation cards joined the words before them
        'P:15',
      ]);
      for (final stop in stops) {
        expect(stop.cards.length, greaterThanOrEqualTo(3), reason: _describe(stop));
        if (!stop.isPractice) expect(stop.cards.length, lessThanOrEqualTo(courseStopMaxCards + 2));
      }
      // Every card is on exactly one learn stop and one practice stop.
      final learnIds = [for (final stop in stops.where((s) => !s.isPractice)) ...stop.cards.map((c) => c.id)];
      final practiceIds = [for (final stop in stops.where((s) => s.isPractice)) ...stop.cards.map((c) => c.id)];
      expect(learnIds.toSet(), hasLength(91));
      expect(learnIds, hasLength(91));
      expect(practiceIds.toSet(), learnIds.toSet());
      expect(practiceIds, hasLength(91));
    });

    test('a split category: balanced parts in step order; stops follow their first card\'s step', () {
      final stops = _a1(a1LikeSteps());
      final forms = stops.where((stop) => stop.category == 'morphology').toList();
      expect([for (final stop in forms) stop.cards.length], [11, 11, 11, 11]);
      expect(forms[1].cards.map((c) => c.id), [34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44]);
      final sentences = stops.where((stop) => stop.category == 'syntax').toList();
      expect([for (final stop in sentences) stop.cards.length], [10, 9]);
      final learn = stops.where((stop) => !stop.isPractice).toList();
      for (var i = 1; i < learn.length; i++) {
        expect(learn[i].cards.first.step, greaterThan(learn[i - 1].cards.first.step));
      }
    });

    test('a practice stop covers the learn stops since the last one', () {
      final stops = _a1(a1LikeSteps());
      final practice = stops.firstWhere((stop) => stop.isPractice);
      expect(practice.learnStops.map(_describe), ['introduction:0:4', 'phonology:0:10', 'pragmatics:0:8']);
      expect(practice.cards.map((c) => c.id), [for (var id = 1; id <= 22; id++) id]);
    });

    test('a category of 12 is one stop; of 13 two (7 + 6); of 25 three (9 + 8 + 8)', () {
      List<int> sizes(int count) => [
            for (final stop in _a1(_run('morphology', 1, count)))
              if (!stop.isPractice) stop.cards.length,
          ];
      expect(sizes(12), [12]);
      expect(sizes(13), [7, 6]);
      expect(sizes(25), [9, 8, 8]);
      expect(sizes(1), [1], reason: 'a level of one card is one stop');
    });

    test('a category of 1 or 2 cards joins the stop before it, or after it when it comes first', () {
      final before = _a1([..._run('morphology', 1, 5), ..._run('syntax', 6, 2), ..._run('phonology', 8, 4)]);
      expect(before.map(_describe), ['morphology:0:7', 'phonology:0:4', 'P:11']);
      expect(before.first.cards.map((c) => c.id), [1, 2, 3, 4, 5, 6, 7]);

      final first = _a1([..._run('syntax', 1, 1), ..._run('morphology', 2, 5)]);
      expect(first.map(_describe), ['morphology:0:6', 'P:6'], reason: 'the bigger category names the stop');
      expect(first.first.cards.map((c) => c.id), [1, 2, 3, 4, 5, 6]);

      final smalls = _a1([..._run('syntax', 1, 2), ..._run('phonology', 3, 1)]);
      expect(smalls.map(_describe), ['syntax:0:3', 'P:3'], reason: 'small ones only: together');
    });

    test('a small category never makes a stop of more than 12: the stop after, or its own', () {
      final after = _a1([..._run('a', 1, 12), ..._run('b', 13, 2), ..._run('c', 15, 5)]);
      expect(after.map(_describe), ['a:0:12', 'c:0:7', 'P:19'], reason: 'b cannot join a (14): it joins c');
      expect(after[1].cards.map((c) => c.id), [13, 14, 15, 16, 17, 18, 19]);

      final alone = _a1([..._run('a', 1, 12), ..._run('b', 13, 2), ..._run('c', 15, 12)]);
      expect(alone.map(_describe), ['a:0:12', 'b:0:2', 'c:0:12', 'P:26'], reason: 'nowhere to go: on its own');

      final trailing = _a1([..._run('a', 1, 12), ..._run('d', 13, 2), ..._run('e', 15, 2)]);
      expect(trailing.map(_describe), ['a:0:12', 'd:0:4', 'P:16'], reason: 'two small ones after a full stop: together');

      for (final stop in [...after, ...alone, ...trailing].where((stop) => !stop.isPractice)) {
        expect(stop.cards.length, lessThanOrEqualTo(courseStopMaxCards));
      }
    });

    test('the practice after 2 or 3 stops, whatever their size', () {
      final four = _a1([..._run('a', 1, 4), ..._run('b', 5, 4), ..._run('c', 9, 4), ..._run('d', 13, 4)]);
      expect(four.map(_describe), ['a:0:4', 'b:0:4', 'P:8', 'c:0:4', 'd:0:4', 'P:8']);

      final big = _a1([..._run('a', 1, 12), ..._run('b', 13, 12), ..._run('c', 25, 12)]);
      expect(big.map(_describe), ['a:0:12', 'b:0:12', 'c:0:12', 'P:36']);
    });

    test('each level has its own path; stop keys are unique', () {
      final path = CoursePath.of(_levels([
        ..._run('morphology', 1, 3),
        ..._run('syntax', 4, 3),
        courseStep(7, cefr: 'A2'),
      ]));
      expect(path.stopsOf('A1').map(_describe), ['morphology:0:3', 'syntax:0:3', 'P:6']);
      expect(path.stopsOf('A2').map(_describe), ['morphology:0:1', 'P:1']);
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
        courseStep(1, inDeck: true, bin: 1, practiced: true),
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
      expect(stops.map(_describe), ['morphology:0:3', 'syntax:0:3', 'P:6']);
      expect(stops.where((stop) => !stop.isPractice).every((stop) => stop.isComingSoon && !stop.isDone), isTrue);
      expect(stops.last.isComingSoon, isTrue);
      expect(stops.last.isDone, isFalse);
      expect(path.current, isNull);
      expect(path.newCardIds, isEmpty);
      expect(CourseLessonCounts.of(levels).newBlocked, CourseNewBlocked.comingSoon);
    });
  });

  group('practice stops', () {
    test('done when each made card was practised in a practice lesson, not by its Leitner bin', () {
      final open = _a1(_nine(practiced: {1}, bin: 3));
      expect(open.last.isPractice, isTrue);
      expect(open.last.isDone, isFalse, reason: 'a high Leitner bin is not a practice');
      expect(open.last.practicedCount, 1);

      final done = _a1(_nine(practiced: {for (var id = 1; id <= 9; id++) id}));
      expect(done.last.isDone, isTrue);
      expect(done.last.practiceCardIds, [1, 2, 3, 4, 5, 6, 7, 8, 9]);
    });

    test('a practice stop asks all its made cards in the deck; one coming soon does not keep it from done', () {
      final stop = _a1([
        courseStep(1, inDeck: true, bin: 2, practiced: true),
        courseStep(2, hasCard: false),
        courseStep(3, inDeck: true, bin: 1, graduated: true, practiced: true),
      ]).last;
      expect(stop.isPractice, isTrue);
      expect(stop.practiceCardIds, [1, 3]);
      expect(stop.isDone, isTrue);
    });

    test('a practice stop is done in lessons of 3 or 4 of its cards not practised yet, recomputed', () {
      List<int> lesson(int count, Set<int> practiced) => _a1([
            for (var id = 1; id <= count; id++)
              courseStep(id, inDeck: true, bin: 1, practiced: practiced.contains(id)),
          ]).last.practiceLessonIds();
      expect(lesson(9, {}), [1, 2, 3], reason: '9 = 3 + 3 + 3');
      expect(lesson(9, {1, 2, 3}), [4, 5, 6]);
      expect(lesson(9, {1, 2, 3, 4, 5, 6}), [7, 8, 9]);
      expect(lesson(14, {}), [1, 2, 3, 4], reason: '14 = 4 + 4 + 3 + 3');
      expect(lesson(14, {1, 2, 3, 4}), [5, 6, 7, 8], reason: '10 left = 4 + 3 + 3');
      expect(lesson(14, {1, 2, 3, 4, 5, 6, 7, 8}), [9, 10, 11], reason: '6 left = 3 + 3');
      expect(lesson(14, {2, 4, 6, 8, 10}), [1, 3, 5], reason: 'the ones not practised, in step order');
      expect(lesson(5, {}), [1, 2, 3, 4, 5], reason: 'up to 5: one lesson');
    });

    test('a done practice stop practises again: a lesson of that size from all its cards, at random', () {
      final stop = _a1([
        for (var id = 1; id <= 9; id++) courseStep(id, category: 'c${(id - 1) % 2}', inDeck: true, bin: 1, practiced: true),
      ]).last;
      expect(stop.isDone, isTrue);
      final again = stop.practiceLessonIds(random: Random(4));
      expect(again, hasLength(3));
      expect(again.toSet(), hasLength(3));
      expect(again.every((id) => id >= 1 && id <= 9), isTrue);
    });

    test('the path\'s practice lesson is the current practice stop\'s next lesson', () {
      final first = CoursePath.of(_levels(_nine()));
      expect(first.current?.isPractice, isTrue);
      expect(first.practiceCardIds, [1, 2, 3]);
      final later = CoursePath.of(_levels(_nine(practiced: {1, 2, 3, 4, 5, 6})));
      expect(later.practiceCardIds, [7, 8, 9]);
      expect(CourseLessonCounts.of(_levels(_nine(practiced: {1, 2, 3}))).practiceStopCardIds, [4, 5, 6]);
    });
  });

  group('in order', () {
    test('the practice stop is current once the learn stops before it are done; everything after it is locked',
        () {
      final path = CoursePath.of(_levels([..._nine(), ..._run('d', 10, 3), ..._run('e', 13, 3)]));
      final stops = path.stopsOf('A1');
      expect(stops.map(_describe), ['c0:0:3', 'c1:0:3', 'c2:0:3', 'P:9', 'd:0:3', 'e:0:3', 'P:6']);
      expect(path.current, same(stops[3]), reason: 'not the learn stop after it');
      expect(path.newCardIds, isEmpty, reason: 'New never takes cards from a stop after the current one');
      expect(path.practiceCardIds, [1, 2, 3], reason: 'its first lesson: 9 = 3 + 3 + 3');
      expect([for (final stop in stops) path.isLocked(stop)], [false, false, false, false, true, true, true]);
      final counts = CourseLessonCounts.of(_levels([..._nine(), ..._run('d', 10, 3), ..._run('e', 13, 3)]));
      expect(counts.newBlocked, CourseNewBlocked.practiceFirst);
      expect(counts.practiceStopCardIds, [1, 2, 3]);
      expect(counts.canLearn, isFalse);
      expect(counts.freshCount, 6);
    });

    test('a learn stop is current while it has new cards; the practice after it is locked until then', () {
      final path = CoursePath.of(_levels(_nine(thirdAdded: false)));
      final stops = path.stopsOf('A1');
      expect(path.current, same(stops[2]));
      expect(path.newCardIds, [7, 8, 9]);
      expect(path.practiceCardIds, isEmpty);
      expect(path.isLocked(stops[3]), isTrue);
      expect(path.isLocked(stops[1]), isFalse, reason: 'done');
    });

    test('a done practice stop lets the path go on; later levels are locked while one is current', () {
      final steps = [
        ..._nine(practiced: {for (var id = 1; id <= 9; id++) id}),
        ..._run('d', 10, 3),
        ..._run('e', 13, 3),
        ..._run('f', 20, 3).map((step) => courseStep(step.id, category: 'f', cefr: 'A2')),
      ];
      final path = CoursePath.of(_levels(steps));
      expect(path.current?.category, 'd');
      expect(path.newCardIds, [10, 11, 12]);
      expect(path.stopsOf('A1')[3].isDone, isTrue);
      expect([for (final stop in path.stopsOf('A2')) path.isLocked(stop)], [true, true]);
    });

    test('a stop whose cards are all coming soon is skipped: never current, never in the way', () {
      final path = CoursePath.of(_levels([
        ..._run('a', 1, 3, inDeck: true),
        for (var id = 4; id <= 6; id++) courseStep(id, category: 'b', hasCard: false),
        ..._run('c', 7, 3, inDeck: true),
      ]));
      final stops = path.stopsOf('A1');
      expect(stops.map(_describe), ['a:0:3', 'b:0:3', 'c:0:3', 'P:9']);
      expect(path.current, same(stops[3]), reason: 'b is coming soon: the practice is next');
      expect(path.stopsOf('A1').last.practiceCardIds, [1, 2, 3, 7, 8, 9]);
      expect(path.practiceCardIds, [1, 2, 3], reason: '6 = 3 + 3');

      final onlySoon = CoursePath.of(_levels([
        for (var id = 1; id <= 6; id++) courseStep(id, category: 'c${id ~/ 4}', hasCard: false),
      ]));
      expect(onlySoon.current, isNull, reason: 'a practice stop with no made card is coming soon too');
      expect([for (final stop in onlySoon.stopsOf('A1')) onlySoon.isLocked(stop)], everyElement(isFalse));
    });

    test('everything done: no current, nothing locked', () {
      final path = CoursePath.of(_levels(_nine(practiced: {for (var id = 1; id <= 9; id++) id})));
      expect(path.current, isNull);
      expect(path.stopsOf('A1').every((stop) => stop.isDone && !path.isLocked(stop)), isTrue);
      expect(CourseLessonCounts.of(_levels(_nine(practiced: {for (var id = 1; id <= 9; id++) id}))).newBlocked,
          CourseNewBlocked.allInDeck);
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
