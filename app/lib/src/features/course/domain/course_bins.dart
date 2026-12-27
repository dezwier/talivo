import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/domain/leitner_tally.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

/// The cards in the bins: the made ones ([CourseStep.hasCard]; a card coming soon is in none),
/// less the new cards of stops the [path] keeps locked ([CoursePath.isCardLocked]): New holds only
/// what the learner can learn now, and a locked stop's cards join it as the path opens the stop.
/// Nor the ones that take Premium. Without [path], the board's own.
Iterable<CourseStep> _inBins(CourseBoard board, CoursePath? path) {
  final route = path ?? CoursePath.of(courseBoardLevels(board));
  return board.steps.where(
    (step) => step.hasCard && !step.locked && (step.inDeck || step.graduated || step.leitnerBin > 0 || !route.isCardLocked(step.id)),
  );
}

/// The theory cards' Leitner bins, for the bins chart, with the board's settings; with [where] (a
/// filter) only the cards that pass it.
LeitnerDistribution courseLeitnerDistribution(
  CourseBoard board, {
  CoursePath? path,
  bool Function(CourseStep step)? where,
}) =>
    leitnerTally<CourseStep>(
      where == null ? _inBins(board, path) : _inBins(board, path).where(where),
      binOf: (step) => step.leitnerBin,
      isDue: (step) => step.due,
      languageCode: board.learningLanguage,
      settings: board.leitner,
    );

/// The cards of [bin] (as [courseLeitnerDistribution] counts them), in step order.
List<CourseStep> courseBinCards(CourseBoard board, int bin, {CoursePath? path, bool Function(CourseStep step)? where}) =>
    [for (final step in _inBins(board, path)) if (step.leitnerBin == bin && (where == null || where(step))) step]
      ..sort((a, b) => a.step != b.step ? a.step.compareTo(b.step) : a.id.compareTo(b.id));
