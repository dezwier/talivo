import 'package:archipelago/src/features/course/domain/course_cefr.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

/// What a square of the board shows.
enum CourseStepState {
  /// The card is not generated yet: locked, "coming soon".
  comingSoon,

  /// A card not in the deck yet.
  fresh,

  /// In the deck, not due: its Leitner bin shows as dots.
  inDeck,

  /// In the deck and due for review: a badge. Graduated cards too: the server keeps them due
  /// (`due` follows `next_review_at` alone) and its review asks them.
  due,

  /// Learned for good, not due now.
  graduated,
}

CourseStepState courseStepState(CourseStep step) {
  if (!step.hasCard) return CourseStepState.comingSoon;
  if (step.inDeck && step.due) return CourseStepState.due;
  if (step.graduated) return CourseStepState.graduated;
  if (step.inDeck) return CourseStepState.inDeck;
  return CourseStepState.fresh;
}

/// One CEFR level of the board: its squares in course order.
class CourseLevel {
  const CourseLevel({required this.cefr, required this.steps});

  final String cefr;
  final List<CourseStep> steps;

  /// Every card of the level is in the deck (or learned) and none is still to come.
  bool get isComplete => steps.isNotEmpty && steps.every((step) => step.hasCard && (step.inDeck || step.graduated));
}

/// The board's squares grouped by CEFR level (A1 to C2), each level in step order.
List<CourseLevel> courseBoardLevels(CourseBoard board) {
  final byLevel = <String, List<CourseStep>>{};
  for (final step in board.steps) {
    final cefr = courseNormalizeCefr(step.cefr);
    if (cefr.isEmpty) continue;
    byLevel.putIfAbsent(cefr, () => []).add(step);
  }
  final keys = byLevel.keys.toList()
    ..sort((a, b) {
      final order = courseCefrOrderIndex(a).compareTo(courseCefrOrderIndex(b));
      return order != 0 ? order : a.compareTo(b);
    });
  return [
    for (final key in keys)
      CourseLevel(
        cefr: key,
        steps: byLevel[key]!
          ..sort((a, b) {
            final order = a.step.compareTo(b.step);
            return order != 0 ? order : a.id.compareTo(b.id);
          }),
      ),
  ];
}

/// The square to go to next: the first card on the path not in the deck yet.
CourseStep? courseNextStep(List<CourseLevel> levels) {
  for (final level in levels) {
    for (final step in level.steps) {
      if (courseStepState(step) == CourseStepState.fresh) return step;
    }
  }
  return null;
}

/// The level the learner is on: the level of [courseNextStep], else the first level that is not
/// complete, else the last one.
String? courseCurrentLevel(List<CourseLevel> levels) {
  if (levels.isEmpty) return null;
  final next = courseNextStep(levels);
  if (next != null) return courseNormalizeCefr(next.cefr);
  for (final level in levels) {
    if (!level.isComplete) return level.cefr;
  }
  return levels.last.cefr;
}

/// How many cards of the board are due for review.
int courseDueCount(CourseBoard board) =>
    board.steps.where((step) => courseStepState(step) == CourseStepState.due).length;
