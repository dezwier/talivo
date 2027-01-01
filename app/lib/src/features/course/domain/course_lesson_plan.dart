import 'dart:math';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';

/// The lessons the Course tab starts, as the Learn tab's: New, Review and Practice.
enum CourseLessonKind {
  /// The next cards on the board not in the deck: each card's discovery, then its question.
  learn('new', LessonScenario.newCards),

  /// The due cards, by their questions.
  review('learned', LessonScenario.reviewCards),

  /// Cards still being learned (in the deck, not due, not graduated), by their questions; their
  /// Leitner bins stay as they are.
  practice('practice', LessonScenario.practiceCards);

  const CourseLessonKind(this.apiKind, this.scenario);

  /// The lesson's `kind` for `POST /lessons/complete`.
  final String apiKind;

  /// The Learn tab's lesson it looks like (the header's icon, the practice Finish).
  final LessonScenario scenario;

  /// New cards are discovered before they are asked.
  bool get discover => this == learn;
}

/// How many cards a Review or Practice lesson asks at most.
const courseQuestionLessonSize = 10;

/// Why New has nothing to start.
enum CourseNewBlocked {
  /// The cards still to learn are not made yet.
  comingSoon,

  /// Every card of the course is in the deck.
  allInDeck,

  /// The next cards take Premium ([CourseLessonCounts.premiumLevel]).
  premium,

  /// The stop to learn next has new cards, none of which pass the filter.
  filtered,
}

/// What the Course tab's start card offers, read from the board.
class CourseLessonCounts {
  const CourseLessonCounts({
    required this.newCardIds,
    required this.freshCardIds,
    required this.comingSoonCount,
    required this.dueCardIds,
    required this.deckCardIds,
    required this.practiceCardIds,
    required this.masteredFraction,
    this.premiumLevel,
    this.reviewCardIds,
    this.newFilteredOut = false,
  });

  /// From the board's levels (in course order); New from their [path] (built from [levels] when
  /// not given). With [where] (a filter) only the cards that pass it count, and the lessons take
  /// only those.
  factory CourseLessonCounts.of(List<CourseLevel> levels, {CoursePath? path, bool Function(CourseStep step)? where}) {
    final deck = <int>[];
    final practice = <int>[];
    final dueIds = <int>[];
    var comingSoon = 0;
    var cards = 0;
    var graduated = 0;
    for (final level in levels) {
      for (final step in level.steps) {
        if (where != null && !where(step)) continue;
        final state = courseStepState(step);
        if (state == CourseStepState.comingSoon) {
          comingSoon++;
          continue;
        }
        cards++;
        if (step.graduated) graduated++;
        if (state == CourseStepState.due) dueIds.add(step.id);
        if (step.inDeck) deck.add(step.id);
        if (state == CourseStepState.inDeck) practice.add(step.id);
      }
    }
    final route = path ?? CoursePath.of(levels);
    final newCardIds = route.newCardIdsWhere(where);
    return CourseLessonCounts(
      newCardIds: newCardIds,
      reviewCardIds: where == null ? null : dueIds,
      newFilteredOut: newCardIds.isEmpty && route.newCardIds.isNotEmpty,
      freshCardIds: [
        for (final level in levels)
          for (final stop in route.stopsOf(level.cefr))
            for (final step in stop.freshCards)
              if (where == null || where(step)) step.id,
      ],
      comingSoonCount: comingSoon,
      dueCardIds: dueIds,
      deckCardIds: deck,
      practiceCardIds: practice,
      masteredFraction: cards == 0 ? 0 : graduated / cards,
      premiumLevel: route.premiumLevel,
    );
  }

  static const empty = CourseLessonCounts(
    newCardIds: [],
    freshCardIds: [],
    comingSoonCount: 0,
    dueCardIds: [],
    deckCardIds: [],
    practiceCardIds: [],
    masteredFraction: 0,
  );

  /// The cards of the next New lesson: the next new cards of the current stop, in step order.
  final List<int> newCardIds;

  /// Cards with content not in the deck yet, in the order the New lessons take them: stop after
  /// stop along the path.
  final List<int> freshCardIds;
  final int comingSoonCount;

  /// The cards due for review, in board order.
  final List<int> dueCardIds;

  int get freshCount => freshCardIds.length;
  int get dueCount => dueCardIds.length;

  /// The cards in the deck, in board order.
  final List<int> deckCardIds;

  /// The cards Practice picks from, in board order: in the deck and still being learned (not
  /// due for review, not graduated), as the Words' practice.
  final List<int> practiceCardIds;

  /// Graduated cards of the cards that exist.
  final double masteredFraction;

  /// The level Premium opens, when the next cards take it.
  final String? premiumLevel;

  /// Under a filter, the due cards Review picks from (those that pass it); null without one: it
  /// picks from all of [dueCardIds].
  final List<int>? reviewCardIds;

  /// The stop to learn next has new cards, but the filter lets none through.
  final bool newFilteredOut;

  bool get canLearn => newCardIds.isNotEmpty;

  /// Every card a [kind] lesson could ask, in board order (the new ones along the path): what fills
  /// it when cards it picked cannot be had.
  List<int> candidateIds(CourseLessonKind kind) => switch (kind) {
        CourseLessonKind.learn => freshCardIds,
        CourseLessonKind.review => reviewCardIds ?? dueCardIds,
        CourseLessonKind.practice => practiceCardIds,
      };

  /// Null while New has cards.
  CourseNewBlocked? get newBlocked => canLearn
      ? null
      : newFilteredOut
          ? CourseNewBlocked.filtered
          : premiumLevel != null
          ? CourseNewBlocked.premium
          : comingSoonCount > 0
              ? CourseNewBlocked.comingSoon
              : CourseNewBlocked.allInDeck;
}

/// The cards to keep on the device for the next lessons: the next 20 new ones, up to 50 that are
/// due and up to 100 to practise.
List<int> courseCardIdsToKeep(CourseLessonCounts counts) => {
      ...counts.freshCardIds.take(20),
      ...counts.dueCardIds.take(50),
      ...counts.practiceCardIds.take(100),
    }.toList();

/// The cards a Review lesson asks: the first [courseQuestionLessonSize] due ones, in no order (cards
/// learned together fall due together, so their order is the course's).
List<int> courseReviewCardIds(CourseLessonCounts counts, {Random? random}) =>
    counts.candidateIds(CourseLessonKind.review).take(courseQuestionLessonSize).toList()..shuffle(random ?? Random());

/// The cards a Practice lesson asks: at most [courseQuestionLessonSize] of [practiceCardIds]
/// ([CourseLessonCounts.practiceCardIds]), at random.
List<int> coursePracticeCardIds(List<int> practiceCardIds, {Random? random}) =>
    (List.of(practiceCardIds)..shuffle(random ?? Random())).take(courseQuestionLessonSize).toList();
