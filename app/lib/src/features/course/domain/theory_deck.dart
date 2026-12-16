import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

/// The learned theory cards of one learn stop of the Course path (its category, or a part of it).
class TheoryDeckGroup {
  const TheoryDeckGroup({required this.stop, required this.cards});

  final CourseStop stop;

  /// The stop's cards in the learner's deck, in step order.
  final List<CourseStep> cards;

  String get cefr => stop.cefr;
}

/// A card the learner has learned: made, and in their deck (or graduated).
bool theoryCardLearned(CourseStep step) => step.hasCard && (step.inDeck || step.graduated);

/// The learner's theory cards as the Cards tab lists them in Theory mode: grouped by the path's
/// learn stops, level by level in path order; stops without a learned card are left out (practice
/// stops repeat their learn stops' cards and are left out too).
List<TheoryDeckGroup> theoryDeckGroups(List<CourseLevel> levels, CoursePath path) => [
      for (final level in levels)
        for (final stop in path.stopsOf(level.cefr))
          if (!stop.isPractice)
            if (stop.cards.where(theoryCardLearned).toList() case final cards when cards.isNotEmpty)
              TheoryDeckGroup(stop: stop, cards: cards),
    ];
