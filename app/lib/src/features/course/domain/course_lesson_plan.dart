import 'dart:math';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';

/// The lessons the Course tab starts, as the Learn tab's: New, Review and Practice.
enum CourseLessonKind {
  /// The next cards on the board not in the deck: each card's discovery, then its question.
  learn('new', LessonScenario.newCards),

  /// The due cards, by their questions.
  review('learned', LessonScenario.reviewCards),

  /// Cards of the deck, by their questions; their Leitner bins stay as they are.
  practice('practice', LessonScenario.practiceCards);

  const CourseLessonKind(this.apiKind, this.scenario);

  /// The lesson's `kind` for `POST /lessons/complete`.
  final String apiKind;

  /// The Learn tab's lesson it looks like (the header's icon, the practice Finish).
  final LessonScenario scenario;

  /// New cards are discovered before they are asked.
  bool get discover => this == learn;
}

/// The most cards the server takes in one review (`CourseReviewRequest.max_n`, `api/app/schemas/course.py:114`);
/// a practice stop (at most 27 cards: 15 before the last stop, plus a stop of 12) must stay under it.
const courseLessonMaxCards = 30;

/// How many cards a Review or Practice lesson asks at most.
const courseQuestionLessonSize = 10;

/// Why New has nothing to start.
enum CourseNewBlocked {
  /// The cards still to learn are not made yet.
  comingSoon,

  /// Every card of the course is in the deck.
  allInDeck,

  /// The current stop is a practice stop: it comes before any new card.
  practiceFirst,
}

/// What the Course tab's start card offers, read from the board.
class CourseLessonCounts {
  const CourseLessonCounts({
    required this.newCardIds,
    required this.freshCount,
    required this.comingSoonCount,
    required this.dueCount,
    required this.deckCardIds,
    required this.masteredFraction,
    this.practiceStopCardIds = const [],
  });

  /// From the board's levels (in course order); New from their [path] (built from [levels] when
  /// not given).
  factory CourseLessonCounts.of(List<CourseLevel> levels, {CoursePath? path}) {
    final fresh = <int>[];
    final deck = <int>[];
    var comingSoon = 0;
    var due = 0;
    var cards = 0;
    var graduated = 0;
    for (final level in levels) {
      for (final step in level.steps) {
        final state = courseStepState(step);
        if (state == CourseStepState.comingSoon) {
          comingSoon++;
          continue;
        }
        cards++;
        if (step.graduated) graduated++;
        if (state == CourseStepState.fresh) fresh.add(step.id);
        if (state == CourseStepState.due) due++;
        if (step.inDeck) deck.add(step.id);
      }
    }
    final route = path ?? CoursePath.of(levels);
    return CourseLessonCounts(
      newCardIds: route.newCardIds,
      practiceStopCardIds: route.practiceCardIds,
      freshCount: fresh.length,
      comingSoonCount: comingSoon,
      dueCount: due,
      deckCardIds: deck,
      masteredFraction: cards == 0 ? 0 : graduated / cards,
    );
  }

  static const empty = CourseLessonCounts(
    newCardIds: [],
    freshCount: 0,
    comingSoonCount: 0,
    dueCount: 0,
    deckCardIds: [],
    masteredFraction: 0,
  );

  /// The cards of the next New lesson: the next new cards of the current stop, in step order.
  final List<int> newCardIds;

  /// Cards with content not in the deck yet.
  final int freshCount;
  final int comingSoonCount;
  final int dueCount;

  /// The cards in the deck, in board order.
  final List<int> deckCardIds;

  /// Graduated cards of the cards that exist.
  final double masteredFraction;

  /// The cards of the current stop's practice lesson when the current stop is a practice stop.
  final List<int> practiceStopCardIds;

  bool get canLearn => newCardIds.isNotEmpty;

  /// Null while New has cards.
  CourseNewBlocked? get newBlocked => canLearn
      ? null
      : practiceStopCardIds.isNotEmpty
          ? CourseNewBlocked.practiceFirst
          : comingSoonCount > 0
              ? CourseNewBlocked.comingSoon
              : CourseNewBlocked.allInDeck;
}

/// The cards a Practice lesson asks: at most [courseQuestionLessonSize] of [deckCardIds], at
/// random.
List<int> coursePracticeCardIds(List<int> deckCardIds, {Random? random}) =>
    (List.of(deckCardIds)..shuffle(random ?? Random())).take(courseQuestionLessonSize).toList();
