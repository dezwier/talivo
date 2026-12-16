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

void main() {
  group('grouping', () {
    test('an A1-like level: category stops of at most 8 in catalog order, a practice stop after 2-3', () {
      final stops = _a1(a1LikeSteps());
      expect(stops.map(_describe).toList(), [
        'introduction:0:4',
        'phonology:1:5',
        'phonology:2:5',
        'P:14',
        'pragmatics:0:8',
        'morphology:1:8',
        'P:16', // the last two hold 16 >= 14 cards: after two
        'morphology:2:8',
        'morphology:3:7',
        'P:15',
        'syntax:1:7',
        'syntax:2:6',
        'morphology:4:7',
        'P:20', // 13 after two: a third
        'morphology:5:7',
        'morphology:6:7',
        'P:14',
        'syntax:3:6',
        'lexicon_semantics:0:4',
        'discourse:0:2',
        'P:12',
      ]);
      for (final stop in stops.where((stop) => !stop.isPractice)) {
        expect(stop.cards.length, lessThanOrEqualTo(courseStopMaxCards));
      }
      // Every card is on exactly one learn stop and one practice stop.
      final learnIds = [for (final stop in stops.where((s) => !s.isPractice)) ...stop.cards.map((c) => c.id)];
      final practiceIds = [for (final stop in stops.where((s) => s.isPractice)) ...stop.cards.map((c) => c.id)];
      expect(learnIds.toSet(), hasLength(91));
      expect(learnIds, hasLength(91));
      expect(practiceIds.toSet(), learnIds.toSet());
      expect(practiceIds, hasLength(91));
    });

    test('a split category: balanced parts in step order, each part its cards in step order', () {
      final stops = _a1(a1LikeSteps());
      final sounds = stops.where((stop) => stop.category == 'phonology').toList();
      expect([for (final stop in sounds) stop.cards.map((c) => c.id).toList()], [
        [5, 6, 7, 8, 9],
        [10, 11, 12, 13, 14],
      ]);
      final forms = stops.where((stop) => stop.category == 'morphology').toList();
      expect([for (final stop in forms) stop.cards.length], [8, 8, 7, 7, 7, 7]);
      expect(forms[2].cards.map((c) => c.id), [39, 40, 41, 42, 43, 44, 55], reason: 'a part may span two runs');
      // Stops follow their first card's step.
      final learn = stops.where((stop) => !stop.isPractice).toList();
      for (var i = 1; i < learn.length; i++) {
        expect(learn[i].cards.first.step, greaterThan(learn[i - 1].cards.first.step));
      }
    });

    test('a practice stop covers the learn stops since the last one', () {
      final stops = _a1(a1LikeSteps());
      final practice = stops.firstWhere((stop) => stop.isPractice);
      expect(practice.learnStops.map(_describe), ['introduction:0:4', 'phonology:1:5', 'phonology:2:5']);
      expect(practice.cards.map((c) => c.id), [for (var id = 1; id <= 14; id++) id]);
    });

    test('a category of exactly 8 is one stop; of 9 two (5 + 4)', () {
      List<int> sizes(int count) => [
            for (final stop in _a1([for (var id = 1; id <= count; id++) courseStep(id)]))
              if (!stop.isPractice) stop.cards.length,
          ];
      expect(sizes(8), [8]);
      expect(sizes(9), [5, 4]);
      expect(sizes(1), [1]);
    });

    test('each level has its own path; stop keys are unique', () {
      final path = CoursePath.of(_levels([
        courseStep(1),
        courseStep(2, category: 'syntax'),
        courseStep(3, cefr: 'A2'),
      ]));
      expect(path.stopsOf('A1').map(_describe), ['morphology:0:1', 'syntax:0:1', 'P:2']);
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
      expect(stops[4].isDone, isFalse);
      expect(path.current, same(stops[4]), reason: 'usage: two of eight in the deck');
      expect(stops[4].deckCount, 2);
      expect(path.newCardIds, [17, 18, 19, 20], reason: 'New: the next four of the current stop');
    });

    test('New takes only what is left of the current stop, skipping cards coming soon', () {
      final path = CoursePath.of(_levels([
        courseStep(1, inDeck: true, bin: 1),
        courseStep(2, hasCard: false),
        courseStep(3),
        courseStep(4, category: 'syntax'),
      ]));
      expect(path.current?.category, 'morphology');
      expect(path.newCardIds, [3]);
      final counts = CourseLessonCounts.of(_levels([
        courseStep(1, inDeck: true, bin: 1),
        courseStep(2, hasCard: false),
        courseStep(3),
        courseStep(4, category: 'syntax'),
      ]));
      expect(counts.newCardIds, [3]);
      expect(counts.freshCount, 2, reason: 'the new cards of the whole course');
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
      final levels = _levels([courseStep(1, hasCard: false), courseStep(2, hasCard: false, category: 'syntax')]);
      final path = CoursePath.of(levels);
      final stops = path.stopsOf('A1');
      expect(stops.map(_describe), ['morphology:0:1', 'syntax:0:1', 'P:2']);
      expect(stops.where((stop) => !stop.isPractice).every((stop) => stop.isComingSoon && !stop.isDone), isTrue);
      expect(stops.last.isOpen, isFalse);
      expect(stops.last.isDone, isFalse);
      expect(path.current, isNull);
      expect(path.newCardIds, isEmpty);
      expect(CourseLessonCounts.of(levels).newBlocked, CourseNewBlocked.comingSoon);
    });
  });

  group('practice stops', () {
    List<CourseStop> stops(List<CourseStep> Function() build) => _a1(build());

    test('open once its learn stops are done; done when each made card was practised in a practice lesson', () {
      CourseStep card(int id, {bool inDeck = true, int bin = 1, bool practiced = false}) =>
          courseStep(id, category: 'c$id', inDeck: inDeck, bin: bin, practiced: practiced);

      final fresh = stops(() => [card(1), card(2), card(3, inDeck: false, bin: 0)]);
      expect(fresh.last.isPractice, isTrue);
      expect(fresh.last.isOpen, isFalse, reason: 'the third stop is not done');

      final open = stops(() => [card(1, practiced: true), card(2), card(3, bin: 3)]);
      expect(open.last.isOpen, isTrue);
      expect(open.last.isDone, isFalse, reason: 'a high Leitner bin is not a practice');
      expect(open.last.practicedCount, 1);

      final done = stops(() => [card(1, practiced: true), card(2, practiced: true), card(3, practiced: true)]);
      expect(done.last.isOpen, isTrue);
      expect(done.last.isDone, isTrue);
      expect(done.last.practiceCardIds, [1, 2, 3]);
    });

    test('a practice stop asks all its made cards in the deck; one coming soon does not keep it from done', () {
      final stop = _a1([
        courseStep(1, inDeck: true, bin: 2, practiced: true),
        courseStep(2, hasCard: false),
        courseStep(3, inDeck: true, bin: 1, graduated: true, practiced: true),
      ]).last;
      expect(stop.isPractice, isTrue);
      expect(stop.isOpen, isTrue);
      expect(stop.practiceCardIds, [1, 3]);
      expect(stop.isDone, isTrue);
    });

    test('a learn stop with no made card does not keep its practice locked', () {
      final path = _a1([
        courseStep(1, category: 'a', inDeck: true, bin: 1),
        courseStep(2, category: 'b', hasCard: false),
        courseStep(3, category: 'c', inDeck: true, bin: 1),
      ]);
      expect(path.map(_describe), ['a:0:1', 'b:0:1', 'c:0:1', 'P:3']);
      expect(path.last.isOpen, isTrue);
      expect(path.last.practiceCardIds, [1, 3]);

      final onlySoon = _a1([courseStep(1, hasCard: false), courseStep(2, category: 'b', hasCard: false)]);
      expect(onlySoon.last.isOpen, isFalse, reason: 'it needs at least one learn stop with made cards');
    });

    test('the biggest practice stop (21 cards: 6, 7 and 8) asks every one of them, within the server cap', () {
      var id = 0;
      final steps = [
        for (final (i, size) in [6, 7, 8].indexed)
          for (var n = 0; n < size; n++) courseStep(++id, category: 'c$i', inDeck: true, bin: 1),
      ];
      final path = _a1(steps);
      expect(path.map(_describe), ['c0:0:6', 'c1:0:7', 'c2:0:8', 'P:21']);
      expect(path.last.practiceCardIds, hasLength(21));
    });

    test('no practice stop of any category mix exceeds the server cap', () {
      for (var first = 1; first <= 8; first++) {
        for (var second = 1; second <= 8; second++) {
          for (var third = 1; third <= 8; third++) {
            var id = 0;
            final steps = [
              for (final (i, size) in [first, second, third].indexed)
                for (var n = 0; n < size; n++) courseStep(++id, category: 'c$i', inDeck: true, bin: 1),
            ];
            for (final stop in _a1(steps).where((stop) => stop.isPractice)) {
              expect(stop.practiceCardIds.length, lessThanOrEqualTo(courseLessonMaxCards), reason: '$first,$second,$third');
            }
          }
        }
      }
    });
  });

  test('a card made later in a finished stop pulls the learner back to it', () {
    final before = CoursePath.of(_levels([
      courseStep(1, inDeck: true, bin: 1),
      courseStep(2, hasCard: false),
      courseStep(3, category: 'syntax'),
    ]));
    expect(before.current?.category, 'syntax');
    final after = CoursePath.of(_levels([
      courseStep(1, inDeck: true, bin: 1),
      courseStep(2),
      courseStep(3, category: 'syntax'),
    ]));
    expect(after.stopsOf('A1').first.isDone, isFalse);
    expect(after.current?.category, 'morphology');
    expect(after.newCardIds, [2]);
  });

  test('New is four cards', () {
    expect(courseNewLessonSize, 4);
  });
}
