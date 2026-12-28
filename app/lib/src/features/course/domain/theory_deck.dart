import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

/// A chapter of the Cards tab in Theory mode: the learned theory cards of one topic at one level
/// ("Sounds · A1"), every learn stop of that category on the level's path together (a split
/// category's parts are one chapter).
class TheoryDeckGroup {
  const TheoryDeckGroup({required this.cefr, required this.category, required this.cards});

  final String cefr;

  /// Its category ([courseCategoryKey]).
  final String category;

  /// The chapter's cards (learned, or open to learn now), in step order.
  final List<CourseStep> cards;

  /// Unique on the board.
  String get key => '$cefr-$category';

  /// [stop] is one of the chapter's.
  bool holds(CourseStop stop) => stop.cefr == cefr && stop.category == category;
}

/// A card the learner has learned: made, and in their deck (or graduated).
bool theoryCardLearned(CourseStep step) => step.hasCard && (step.inDeck || step.graduated);

/// The learner's theory cards as the Cards tab lists them in Theory mode: the learned ones and the
/// ones open to learn now (the new cards of the path's current stop, so a learner without
/// progress sees the first stop's). A chapter per level and topic, level by level, the chapters in
/// the order of their first stop on the path; topics without such a card are left out.
List<TheoryDeckGroup> theoryDeckGroups(List<CourseLevel> levels, CoursePath path) {
  final groups = <TheoryDeckGroup>[];
  final open = {for (final step in path.current?.freshCards ?? const <CourseStep>[]) step.id};
  for (final level in levels) {
    final byCategory = <String, List<CourseStep>>{};
    for (final stop in path.stopsOf(level.cefr)) {
      final cards = byCategory.putIfAbsent(stop.category, () => []);
      cards.addAll(stop.cards.where((step) => theoryCardLearned(step) || open.contains(step.id)));
    }
    for (final MapEntry(key: category, value: cards) in byCategory.entries) {
      if (cards.isEmpty) continue;
      cards.sort((a, b) => a.step != b.step ? a.step.compareTo(b.step) : a.id.compareTo(b.id));
      groups.add(TheoryDeckGroup(cefr: level.cefr, category: category, cards: cards));
    }
  }
  return groups;
}
