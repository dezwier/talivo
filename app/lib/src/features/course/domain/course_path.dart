import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

/// Most cards a learn stop holds: a larger category is split into balanced parts.
const courseStopMaxCards = 8;

/// A practice stop comes after this many learn stops ...
const coursePracticeEvery = 3;

/// ... or after two when those two hold at least this many cards.
const coursePracticeEarlyCards = 14;

/// A card's category as the path groups it: `Lexicon-Semantics` and `lexicon_semantics` are one.
String courseCategoryKey(String category) =>
    category.trim().toLowerCase().replaceAll(RegExp(r'[-_\s]+'), '_');

bool _hasCard(CourseStep step) => step.hasCard;

bool _inDeck(CourseStep step) => step.inDeck || step.graduated;

/// One stop on a level's path: the cards of one category to learn ([CourseStopKind.learn]), or a
/// practice of the learn stops before it ([CourseStopKind.practice]).
class CourseStop {
  const CourseStop.learn({
    required this.cefr,
    required this.index,
    required this.category,
    required this.part,
    required this.cards,
  })  : kind = CourseStopKind.learn,
        learnStops = const [];

  CourseStop.practice({required this.cefr, required this.index, required this.learnStops})
      : kind = CourseStopKind.practice,
        category = '',
        part = 0,
        cards = [for (final stop in learnStops) ...stop.cards];

  final CourseStopKind kind;
  final String cefr;

  /// Its place on the level's path, from 0.
  final int index;

  /// A learn stop's category ([courseCategoryKey]); empty on a practice stop.
  final String category;

  /// A learn stop's part of its category, from 1, when the category is split; 0 when it is not.
  final int part;

  /// The stop's cards in step order: a practice stop's are those of its [learnStops].
  final List<CourseStep> cards;

  /// The learn stops a practice stop practises.
  final List<CourseStop> learnStops;

  /// Unique on the board.
  String get key => '$cefr-$index';

  bool get isPractice => kind == CourseStopKind.practice;

  /// The cards that are made (not "coming soon").
  Iterable<CourseStep> get contentCards => cards.where(_hasCard);

  /// No card of the stop is made yet.
  bool get isComingSoon => !cards.any(_hasCard);

  /// Its cards in the deck.
  int get deckCount => contentCards.where(_inDeck).length;

  /// Its made cards a practice lesson has answered ([CourseStep.practiced]).
  int get practicedCount => contentCards.where((step) => step.practiced).length;

  /// Made cards not in the deck yet, in step order.
  List<CourseStep> get freshCards => [for (final step in contentCards) if (!_inDeck(step)) step];

  /// A card of the stop is due for review.
  bool get hasDue => contentCards.any((step) => _inDeck(step) && step.due);

  /// A learn stop: every made card is in the deck. A practice stop: a practice lesson answered
  /// every made card ([CourseStep.practiced]). A stop with no made card is never done; a card made
  /// later in a done stop makes it not done again (the learner goes back to it).
  bool get isDone {
    if (isComingSoon) return false;
    return isPractice ? contentCards.every((step) => step.practiced) : contentCards.every(_inDeck);
  }

  /// A practice stop opens when its learn stops with made cards (at least one) are done: a learn
  /// stop still all "coming soon" does not keep it locked. A learn stop is always open.
  bool get isOpen {
    if (!isPractice) return true;
    final made = learnStops.where((stop) => !stop.isComingSoon);
    return made.isNotEmpty && made.every((stop) => stop.isDone);
  }

  /// The cards a practice of this stop asks, one question each: its made cards in the deck, in
  /// step order.
  List<int> get practiceCardIds => [for (final step in contentCards) if (_inDeck(step)) step.id];
}

enum CourseStopKind { learn, practice }

/// [cards] in order, cut into the fewest parts of at most [max], the larger parts first and no
/// two parts more than one card apart (10 → 5 + 5, 44 → 8 + 8 + 7 + 7 + 7 + 7).
List<List<T>> courseSplitEvenly<T>(List<T> cards, int max) {
  if (cards.isEmpty) return const [];
  final parts = (cards.length + max - 1) ~/ max;
  final base = cards.length ~/ parts;
  final extra = cards.length % parts;
  final result = <List<T>>[];
  var start = 0;
  for (var i = 0; i < parts; i++) {
    final size = base + (i < extra ? 1 : 0);
    result.add(cards.sublist(start, start + size));
    start += size;
  }
  return result;
}

/// The path of one level: its cards grouped by category, a category split into stops of at most
/// [courseStopMaxCards]; the stops in the order of their first card's step; after every
/// [coursePracticeEvery] learn stops (two when those hold [coursePracticeEarlyCards] cards or more)
/// a practice stop over them, and one at the end of the level over the learn stops left.
List<CourseStop> coursePathStops(CourseLevel level) {
  final byCategory = <String, List<CourseStep>>{};
  for (final step in level.steps) {
    byCategory.putIfAbsent(courseCategoryKey(step.category), () => []).add(step);
  }
  final chunks = <(String, int, List<CourseStep>)>[
    for (final entry in byCategory.entries)
      for (final (i, cards) in courseSplitEvenly(entry.value, courseStopMaxCards).indexed)
        (entry.key, cards.length < entry.value.length ? i + 1 : 0, cards),
  ]..sort((a, b) {
      final order = a.$3.first.step.compareTo(b.$3.first.step);
      return order != 0 ? order : a.$3.first.id.compareTo(b.$3.first.id);
    });

  final stops = <CourseStop>[];
  var run = <CourseStop>[];
  void practice() {
    stops.add(CourseStop.practice(cefr: level.cefr, index: stops.length, learnStops: run));
    run = [];
  }

  for (final (category, part, cards) in chunks) {
    final stop = CourseStop.learn(cefr: level.cefr, index: stops.length, category: category, part: part, cards: cards);
    stops.add(stop);
    run.add(stop);
    final held = run.fold<int>(0, (sum, stop) => sum + stop.cards.length);
    if (run.length >= coursePracticeEvery || (run.length == 2 && held >= coursePracticeEarlyCards)) practice();
  }
  if (run.isNotEmpty) practice();
  return stops;
}

/// The board as stops: each level's path, and where the learner is.
class CoursePath {
  CoursePath._(this._stops, this.current);

  factory CoursePath.of(List<CourseLevel> levels) {
    final stops = {for (final level in levels) level.cefr: coursePathStops(level)};
    CourseStop? current;
    for (final level in levels) {
      for (final stop in stops[level.cefr]!) {
        if (!stop.isPractice && stop.freshCards.isNotEmpty) {
          current = stop;
          break;
        }
      }
      if (current != null) break;
    }
    return CoursePath._(stops, current);
  }

  final Map<String, List<CourseStop>> _stops;

  /// The first learn stop on the path with a made card not in the deck yet.
  final CourseStop? current;

  List<CourseStop> stopsOf(String cefr) => _stops[cefr] ?? const [];

  /// The cards of the next New lesson: the next [courseNewLessonSize] new cards of [current].
  List<int> get newCardIds => [
        for (final step in current?.freshCards.take(courseNewLessonSize) ?? const <CourseStep>[]) step.id,
      ];
}

/// How many new cards a New lesson brings.
const courseNewLessonSize = 4;
