import 'dart:math';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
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

  test('no new card: nothing to learn, and why (coming soon, every card in the deck, or practice first)', () {
    final soon = _counts([courseStep(1, inDeck: true, bin: 1, practiced: true), courseStep(2, hasCard: false)]);
    expect(soon.newCardIds, isEmpty);
    expect(soon.canLearn, isFalse);
    expect(soon.newBlocked, CourseNewBlocked.comingSoon);

    final allIn = _counts([courseStep(1, inDeck: true, bin: 1, practiced: true)]);
    expect(allIn.canLearn, isFalse);
    expect(allIn.newBlocked, CourseNewBlocked.allInDeck);

    final practiceFirst = _counts([courseStep(1, inDeck: true, bin: 1), courseStep(2, category: 'syntax', cefr: 'A2')]);
    expect(practiceFirst.canLearn, isFalse, reason: 'the practice stop of A1 comes first');
    expect(practiceFirst.newBlocked, CourseNewBlocked.practiceFirst);
    expect(practiceFirst.practiceStopCardIds, [1]);

    expect(_counts([courseStep(1)]).newBlocked, isNull);
  });

  test('Review counts the due cards; Practice the cards in the deck', () {
    final counts = _counts([
      courseStep(1, inDeck: true, bin: 2, due: true),
      courseStep(2, inDeck: true, bin: 8, graduated: true, due: true),
      courseStep(3, inDeck: true, bin: 3),
      courseStep(4),
      courseStep(5, hasCard: false),
    ]);
    expect(counts.dueCount, 2);
    expect(counts.deckCardIds, [1, 2, 3]);
    expect(counts.masteredFraction, closeTo(1 / 4, 1e-9), reason: 'graduated of the cards that exist');

    final empty = _counts([courseStep(1), courseStep(2, hasCard: false)]);
    expect(empty.dueCount, 0);
    expect(empty.deckCardIds, isEmpty);
    expect(empty.masteredFraction, 0);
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
