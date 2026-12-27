import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

/// Most cards of one category a learn stop holds: a larger category is split into balanced parts.
const courseStopMaxCards = 12;

/// A stop's [remaining] new cards as New lessons: one lesson up to 5, else lessons of 3 or 4, as
/// even as possible with the 4s first (6 = 3 + 3, 9 = 3 + 3 + 3, 14 = 4 + 4 + 3 + 3). A lesson
/// never ends a stop's made cards with one or two (a stop of one or two cards, or a card made
/// later, still makes a lesson that small: nothing else is there).
List<int> courseLessonSizes(int remaining) {
  if (remaining <= 0) return const [];
  if (remaining <= 5) return [remaining];
  final lessons = (remaining + 3) ~/ 4;
  final base = remaining ~/ lessons;
  final extra = remaining % lessons;
  return [for (var i = 0; i < lessons; i++) base + (i < extra ? 1 : 0)];
}

/// A card's category as the path groups it: `Lexicon-Semantics` and `lexicon_semantics` are one.
String courseCategoryKey(String category) =>
    category.trim().toLowerCase().replaceAll(RegExp(r'[-_\s]+'), '_');

bool _hasCard(CourseStep step) => step.hasCard;

bool _inDeck(CourseStep step) => step.inDeck || step.graduated;

/// One stop on a level's path: the cards of one category to learn (or of a part of it), however
/// few: a topic of one card is a stop of its own. Reviewing what was learned is the Leitner bins' work, not the
/// path's.
class CourseStop {
  const CourseStop({
    required this.cefr,
    required this.index,
    required this.category,
    required this.part,
    required this.cards,
  });

  final String cefr;

  /// Its place on the level's path, from 0.
  final int index;

  /// Its category ([courseCategoryKey]); every card of the stop has it.
  final String category;

  /// Its part of its category, from 1, when the category is split; 0 when it is not.
  final int part;

  /// The stop's cards in step order.
  final List<CourseStep> cards;

  /// Unique on the board.
  String get key => '$cefr-$index';

  /// The cards that are made (not "coming soon").
  Iterable<CourseStep> get contentCards => cards.where(_hasCard);

  /// No card of the stop is made yet.
  bool get isComingSoon => !cards.any(_hasCard);

  /// Its cards in the deck.
  int get deckCount => contentCards.where(_inDeck).length;

  /// Made cards the learner can add to the deck, in step order.
  List<CourseStep> get freshCards => [for (final step in contentCards) if (!_inDeck(step) && !step.locked) step];

  /// Nothing left to add but cards that take Premium.
  bool get needsPremium => freshCards.isEmpty && contentCards.any((step) => step.locked);

  /// A card of the stop is due for review.
  bool get hasDue => contentCards.any((step) => _inDeck(step) && step.due);

  /// Every made card is in the deck. A stop with no made card is never done; a card made later in
  /// a done stop makes it not done again (the learner goes back to it).
  bool get isDone => !isComingSoon && contentCards.every(_inDeck);
}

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

int _byStep(CourseStep a, CourseStep b) {
  final order = a.step.compareTo(b.step);
  return order != 0 ? order : a.id.compareTo(b.id);
}

/// The path of one level: its cards grouped by category, a stop each however few its cards, a
/// category of more than [courseStopMaxCards] split into balanced stops; the stops in the order of
/// their first card's step.
List<CourseStop> coursePathStops(CourseLevel level) {
  final byCategory = <String, List<CourseStep>>{};
  for (final step in level.steps) {
    byCategory.putIfAbsent(courseCategoryKey(step.category), () => []).add(step);
  }
  final parts = <(String, int, List<CourseStep>)>[
    for (final entry in byCategory.entries)
      for (final (i, cards) in courseSplitEvenly(entry.value, courseStopMaxCards).indexed)
        (entry.key, cards.length < entry.value.length ? i + 1 : 0, List.of(cards)),
  ]..sort((a, b) => _byStep(a.$3.first, b.$3.first));

  return [
    for (final (i, (category, part, cards)) in parts.indexed)
      CourseStop(cefr: level.cefr, index: i, category: category, part: part, cards: cards),
  ];
}

/// The board as stops: each level's path, and where the learner is. The path is walked in order:
/// the current stop is the first one (level by level) not done; every stop after it that is not
/// done is locked. Stops with no made card yet ("coming soon") are skipped:
/// never current, never in the way.
class CoursePath {
  CoursePath._(this._stops, this._order, this._stopOfCard, this.current, this.reached);

  factory CoursePath.of(List<CourseLevel> levels) {
    final stops = {for (final level in levels) level.cefr: coursePathStops(level)};
    final order = [for (final level in levels) ...stops[level.cefr]!];
    final index = order.indexWhere((stop) => !stop.isDone && !stop.isComingSoon);
    return CoursePath._(
      stops,
      {for (final (i, stop) in order.indexed) stop.key: i},
      {
        for (final stop in order)
          for (final card in stop.cards) card.id: stop,
      },
      index < 0 ? null : order[index],
      index >= 0 ? order[index] : order.reversed.where((stop) => !stop.isComingSoon).firstOrNull,
    );
  }

  final Map<String, List<CourseStop>> _stops;

  /// Each card's stop.
  final Map<int, CourseStop> _stopOfCard;

  /// Each stop's place on the whole path.
  final Map<String, int> _order;

  /// The stop to do next: the first with new cards.
  final CourseStop? current;

  /// Where the learner is on the path: [current], or once every made card is done, the last stop
  /// with a made card (stops after it are coming soon). Null when no stop has a made card.
  final CourseStop? reached;

  /// The level Premium opens: the current stop's, when all it has left takes Premium.
  String? get premiumLevel => current != null && current!.needsPremium ? current!.cefr : null;

  /// The free level just finished, when the path stands at the first card of [premiumLevel].
  String? get finishedFreeLevel {
    final here = current;
    if (premiumLevel == null || here!.index > 0 || here.deckCount > 0) return null;
    final levels = _stops.keys.toList();
    final at = levels.indexOf(here.cefr);
    return at > 0 ? levels[at - 1] : null;
  }

  /// While the learner is in a free level and the one after it takes Premium: how far they are
  /// (made cards in the deck), and that next level.
  ({String level, int done, int total, String next})? get beforePremium {
    final here = current;
    if (here == null || here.needsPremium) return null;
    final levels = _stops.keys.toList();
    final at = levels.indexOf(here.cefr);
    if (at + 1 >= levels.length || !stopsOf(levels[at + 1]).any((stop) => stop.needsPremium)) return null;
    final stops = stopsOf(here.cefr);
    return (
      level: here.cefr,
      done: stops.fold(0, (sum, stop) => sum + stop.deckCount),
      total: stops.fold(0, (sum, stop) => sum + stop.contentCards.length),
      next: levels[at + 1],
    );
  }

  List<CourseStop> stopsOf(String cefr) => _stops[cefr] ?? const [];

  /// After [current] and not done: it waits until the stops before it are.
  bool isLocked(CourseStop stop) {
    final here = current;
    if (here == null || stop.isDone) return false;
    return (_order[stop.key] ?? -1) > _order[here.key]!;
  }

  /// The card's stop is [isLocked]: the path does not open it yet. False for a card not on the
  /// path.
  bool isCardLocked(int cardId) {
    final stop = _stopOfCard[cardId];
    return stop != null && isLocked(stop);
  }

  /// The cards of the next New lesson: the first lesson of [courseLessonSizes] over the new cards
  /// left in [current], so the stop is learned in lessons of 3 or 4.
  List<int> get newCardIds => newCardIdsWhere(null);

  /// [newCardIds] among the new cards of [current] that pass [test] (a filter); all of them
  /// without one.
  List<int> newCardIdsWhere(bool Function(CourseStep step)? test) {
    final here = current;
    if (here == null) return const [];
    final fresh = test == null ? here.freshCards : here.freshCards.where(test).toList();
    if (fresh.isEmpty) return const []; // the rest takes Premium, or the filter leaves none
    return [for (final step in fresh.take(courseLessonSizes(fresh.length).first)) step.id];
  }
}

/// The New lesson size the start card names while New has no cards (the path gives the size
/// otherwise: [CoursePath.newCardIds]).
const courseNewLessonSize = 4;
