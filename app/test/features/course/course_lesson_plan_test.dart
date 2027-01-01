import 'dart:math';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:flutter_test/flutter_test.dart';

import 'course_fakes.dart';

CourseLessonCounts _counts(List steps) =>
    CourseLessonCounts.of(courseBoardLevels(courseBoard([for (final s in steps) s])));

void main() {
  test('the kinds: New discovers and is kind new, Review is learned, Practice is practice', () {
    expect(CourseLessonKind.learn.apiKind, 'new');
    expect(CourseLessonKind.learn.discover, isTrue);
    expect(CourseLessonKind.learn.scenario, LessonScenario.newCards);
    expect(CourseLessonKind.review.apiKind, 'learned');
    expect(CourseLessonKind.review.discover, isFalse);
    expect(CourseLessonKind.review.scenario, LessonScenario.reviewCards);
    expect(CourseLessonKind.practice.apiKind, 'practice');
    expect(CourseLessonKind.practice.discover, isFalse);
    expect(CourseLessonKind.practice.scenario, LessonScenario.practiceCards);
  });

  test('New: the next new cards of the current stop (coming soon skipped), not past it', () {
    final counts = _counts([
      courseStep(9, cefr: 'A2'),
      courseStep(1, inDeck: true, bin: 1),
      courseStep(2, hasCard: false),
      courseStep(3),
      courseStep(4, inDeck: true, bin: 8, graduated: true),
      courseStep(5),
      courseStep(10, cefr: 'A2'),
    ]);
    expect(counts.newCardIds, [3, 5]);
    expect(counts.freshCount, 4);
    expect(counts.canLearn, isTrue);
  });

  test('New: at most four cards', () {
    final counts = _counts([for (var id = 1; id <= 7; id++) courseStep(id)]);
    expect(counts.newCardIds, [1, 2, 3, 4]);
  });

  test('fewer than four new cards: the lesson has those', () {
    final counts = _counts([courseStep(1, inDeck: true, bin: 1), courseStep(2)]);
    expect(counts.newCardIds, [2]);
    expect(counts.canLearn, isTrue);
  });

  test('no new card: nothing to learn, and why (coming soon, or every card in the deck)', () {
    final soon = _counts([courseStep(1, inDeck: true, bin: 1), courseStep(2, hasCard: false)]);
    expect(soon.newCardIds, isEmpty);
    expect(soon.canLearn, isFalse);
    expect(soon.newBlocked, CourseNewBlocked.comingSoon);

    final allIn = _counts([courseStep(1, inDeck: true, bin: 1)]);
    expect(allIn.canLearn, isFalse);
    expect(allIn.newBlocked, CourseNewBlocked.allInDeck);

    final nextLevel = _counts([courseStep(1, inDeck: true, bin: 1), courseStep(2, category: 'syntax', cefr: 'A2')]);
    expect(nextLevel.canLearn, isTrue, reason: 'no practice stop between A1 and A2');
    expect(nextLevel.newCardIds, [2]);

    expect(_counts([courseStep(1)]).newBlocked, isNull);
  });

  test('the next level takes Premium: no new card, and which level to unlock', () {
    final steps = [
      courseStep(1, inDeck: true, bin: 1),
      courseStep(2, cefr: 'A2', locked: true),
      courseStep(3, cefr: 'A2', locked: true),
    ];
    final counts = _counts(steps);
    expect(counts.newCardIds, isEmpty);
    expect(counts.freshCount, 0);
    expect(counts.newBlocked, CourseNewBlocked.premium);
    expect(counts.premiumLevel, 'A2');
    final path = CoursePath.of(courseBoardLevels(courseBoard(steps)));
    expect(path.finishedFreeLevel, 'A1');

    // A1 not finished yet: its cards come first, nothing about Premium.
    final before = [courseStep(1), courseStep(2, cefr: 'A2', locked: true)];
    expect(_counts(before).newCardIds, [1]);
    expect(_counts(before).newBlocked, isNull);
    expect(CoursePath.of(courseBoardLevels(courseBoard(before))).finishedFreeLevel, isNull);
  });

  test('in A1 with A2 in Premium: how far A1 is; nothing to say when A2 is open', () {
    CoursePath path({required bool locked}) => CoursePath.of(courseBoardLevels(courseBoard([
          for (var id = 1; id <= 3; id++) courseStep(id, inDeck: true, bin: 1),
          courseStep(4),
          courseStep(5, hasCard: false),
          courseStep(6, cefr: 'A2', locked: locked),
        ])));
    expect(path(locked: true).beforePremium, (level: 'A1', done: 3, total: 4, next: 'A2'));
    expect(path(locked: false).beforePremium, isNull);
  });

  test('cards of a Premium level learned before stay in review; finished A1 is no news then', () {
    final steps = [
      courseStep(1, inDeck: true, bin: 1),
      courseStep(2, cefr: 'A2', inDeck: true, bin: 1, due: true),
      courseStep(3, cefr: 'A2', locked: true),
    ];
    expect(_counts(steps).dueCount, 1);
    expect(_counts(steps).newBlocked, CourseNewBlocked.premium);
    expect(CoursePath.of(courseBoardLevels(courseBoard(steps))).finishedFreeLevel, isNull);
  });

  test('Review counts the due cards; Practice the cards still being learned', () {
    final counts = _counts([
      courseStep(1, inDeck: true, bin: 2, due: true),
      courseStep(2, inDeck: true, bin: 8, graduated: true, due: true),
      courseStep(3, inDeck: true, bin: 3),
      courseStep(4),
      courseStep(5, hasCard: false),
    ]);
    expect(counts.dueCount, 2);
    expect(counts.deckCardIds, [1, 2, 3]);
    expect(counts.practiceCardIds, [3], reason: 'not the due one, not the graduated one');

    final graduated = _counts([courseStep(1, inDeck: true, bin: 8, graduated: true), courseStep(2, inDeck: true, bin: 1)]);
    expect(graduated.practiceCardIds, [2], reason: 'a graduated card is not practised, due or not');
    expect(counts.masteredFraction, closeTo(1 / 4, 1e-9), reason: 'graduated of the cards that exist');

    final empty = _counts([courseStep(1), courseStep(2, hasCard: false)]);
    expect(empty.dueCount, 0);
    expect(empty.deckCardIds, isEmpty);
    expect(empty.practiceCardIds, isEmpty);
    expect(empty.masteredFraction, 0);
  });

  /// A board of one level: [fresh] new cards, then [due] due ones, then [practice] in practice.
  CourseLessonCounts countsWith({required int fresh, required int due, required int practice}) => _counts([
        for (var id = 1; id <= fresh + due + practice; id++)
          courseStep(id, inDeck: id > fresh, bin: id > fresh ? 2 : 0, due: id > fresh && id <= fresh + due),
      ]);

  test('the cards to keep: 20 new, 50 due, 100 in practice, no doubles', () {
    final counts = countsWith(fresh: 30, due: 60, practice: 120);
    final ids = courseCardIdsToKeep(counts);
    expect(ids, hasLength(170));
    expect(ids.toSet(), hasLength(170));
    expect(ids.take(20), counts.freshCardIds.take(20));
    expect(ids.skip(20).take(50), counts.dueCardIds.take(50));
    expect(ids.skip(70), counts.practiceCardIds.take(100));
    expect(courseCardIdsToKeep(CourseLessonCounts.empty), isEmpty);
  });

  test('the due cards are listed in board order, with and without a filter', () {
    final steps = [
      courseStep(3, inDeck: true, bin: 2, due: true),
      courseStep(1, inDeck: true, bin: 2, due: true),
      courseStep(2),
    ];
    expect(_counts(steps).dueCardIds, [1, 3]);
    expect(_counts(steps).reviewCardIds, isNull);
    final filtered = CourseLessonCounts.of(courseBoardLevels(courseBoard(steps)), where: (step) => step.id == 3);
    expect(filtered.dueCardIds, [3]);
    expect(filtered.reviewCardIds, [3]);
  });

  test('the new cards are listed as the New lessons take them: stop after stop', () {
    // The current stop's last card comes after the next stop's in the catalog.
    final counts = _counts([
      courseStep(1, inDeck: true, bin: 1),
      for (var id = 2; id <= 9; id++) courseStep(id, category: 'syntax'),
      courseStep(10),
      courseStep(11, cefr: 'A2'),
      courseStep(12, cefr: 'A2', locked: true),
    ]);
    expect(counts.newCardIds, [10]);
    expect(counts.freshCardIds, [10, 2, 3, 4, 5, 6, 7, 8, 9, 11]);
  });

  test('Practice asks at most ten cards of the deck, picked at random', () {
    final deck = [for (var i = 1; i <= 25; i++) i];
    final picked = coursePracticeCardIds(deck, random: Random(3));
    expect(picked, hasLength(10));
    expect(picked.toSet(), hasLength(10));
    expect(deck.toSet().containsAll(picked), isTrue);
    expect(coursePracticeCardIds([4, 2], random: Random(1)).toSet(), {2, 4});
  });
}
