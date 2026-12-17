import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/domain/leitner_tally.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';

/// The board's made cards ([CourseStep.hasCard]): a card coming soon is in no bin.
Iterable<CourseStep> _made(CourseBoard board) => board.steps.where((step) => step.hasCard);

/// The theory cards' Leitner bins, for the bins chart, with the board's settings.
LeitnerDistribution courseLeitnerDistribution(CourseBoard board) => leitnerTally<CourseStep>(
      _made(board),
      binOf: (step) => step.leitnerBin,
      isDue: (step) => step.due,
      languageCode: board.learningLanguage,
      settings: board.leitner,
    );

/// The made cards in [bin], in step order.
List<CourseStep> courseBinCards(CourseBoard board, int bin) =>
    [for (final step in _made(board)) if (step.leitnerBin == bin) step]
      ..sort((a, b) => a.step != b.step ? a.step.compareTo(b.step) : a.id.compareTo(b.id));
