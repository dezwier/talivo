import 'package:archipelago/src/features/course/domain/course_bins.dart';
import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/rules_filter.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:flutter_test/flutter_test.dart';

import 'course_fakes.dart';

void main() {
  final vowels = courseStep(1, category: 'phonology', title: 'Long vowels', repetition: 'drill');
  final accents = courseStep(2, category: 'orthography', title: 'Accents', repetition: 'once');
  final unjudged = courseStep(3, category: 'orthography', title: 'Double letters');

  test('nothing set: every card passes and the filter is not active', () {
    final filter = RulesFilter();
    expect(filter.isActive, isFalse);
    expect([vowels, accents, unjudged].every(filter.matches), isTrue);
  });

  test('the search is on the title, whatever the case', () {
    final filter = RulesFilter()..query = ' VOW ';
    expect(filter.isActive, isTrue);
    expect(filter.matches(vowels), isTrue);
    expect(filter.matches(accents), isFalse);
  });

  test('a subject turned off hides its cards', () {
    final filter = RulesFilter()..subjectsOff = {TheoryCardTopic.orthography};
    expect(filter.isActive, isTrue);
    expect(filter.matches(vowels), isTrue);
    expect(filter.matches(accents), isFalse);
  });

  test('a type turned off hides its cards, and the cards without a type', () {
    final filter = RulesFilter()..typesOff = {RuleType.once};
    expect(filter.isActive, isTrue);
    expect(filter.matches(vowels), isTrue);
    expect(filter.matches(accents), isFalse);
    expect(filter.matches(unjudged), isFalse);
  });

  test('the subjects of the cards, in the order they first come', () {
    expect(RulesFilter.subjectsOf([vowels, accents, unjudged]), [TheoryCardTopic.phonology, TheoryCardTopic.orthography]);
  });

  test('it tells its listeners only when something changes', () {
    var told = 0;
    final filter = RulesFilter()..addListener(() => told++);
    filter.query = 'a';
    filter.query = 'a';
    filter.typesOff = {RuleType.drill};
    filter.typesOff = {RuleType.drill};
    expect(told, 2);
  });

  test('the type of a step comes from the board', () {
    final step = CourseStep.fromJson({'id': 1, 'repetition': 'Drill'});
    expect(RuleType.of(step), RuleType.drill);
    expect(RuleType.of(CourseStep.fromJson({'id': 2})), isNull);
  });

  group('lessons under a filter', () {
    final steps = [
      courseStep(1, category: 'phonology', inDeck: true, bin: 1, due: true),
      courseStep(2, category: 'phonology', inDeck: true, bin: 2),
      courseStep(3, category: 'orthography', inDeck: true, bin: 1, due: true),
      courseStep(4, category: 'orthography', inDeck: true, bin: 3),
      courseStep(5, category: 'orthography'),
      courseStep(6, category: 'orthography', title: 'Accents'),
    ];
    final board = courseBoard(steps);
    final levels = courseBoardLevels(board);

    test('without one, Review asks whatever is due', () {
      final counts = CourseLessonCounts.of(levels);
      expect(counts.reviewCardIds, isNull);
      expect(counts.dueCount, 2);
      expect(counts.practiceCardIds, [2, 4]);
    });

    test('Review, Practice and New take only the cards that pass', () {
      final filter = RulesFilter()..subjectsOff = {TheoryCardTopic.phonology};
      final counts = CourseLessonCounts.of(levels, where: filter.matches);
      expect(counts.dueCount, 1);
      expect(counts.reviewCardIds, [3]);
      expect(counts.practiceCardIds, [4]);
      expect(counts.deckCardIds, [3, 4]);
      expect(counts.newCardIds, [5, 6]);
    });

    test('New says so when the filter leaves none of the stop\'s new cards', () {
      final filter = RulesFilter()..query = 'nothing like it';
      final counts = CourseLessonCounts.of(levels, where: filter.matches);
      expect(counts.canLearn, isFalse);
      expect(counts.newBlocked, CourseNewBlocked.filtered);
      expect(counts.reviewCardIds, isEmpty);
    });

    test('New takes the new cards that pass the search', () {
      final filter = RulesFilter()..query = 'accent';
      expect(CourseLessonCounts.of(levels, where: filter.matches).newCardIds, [6]);
    });

    test('the bins count only the cards that pass', () {
      final filter = RulesFilter()..subjectsOff = {TheoryCardTopic.phonology};
      expect(courseBinCards(board, 1).map((step) => step.id), [1, 3]);
      expect(courseBinCards(board, 1, where: filter.matches).map((step) => step.id), [3]);
    });
  });
}
