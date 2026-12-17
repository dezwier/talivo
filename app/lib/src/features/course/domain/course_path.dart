import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';

/// Most cards of one category a learn stop holds: a larger category is split into balanced parts.
const courseStopMaxCards = 12;

/// A category with at most this many cards at a level joins a neighbouring stop: no stop forces a
/// lesson of one or two cards.
const courseSmallCategoryCards = 2;

/// A stop's [remaining] new cards as New lessons: one lesson up to 5, else lessons of 3 or 4, as
/// even as possible with the 4s first (6 = 3 + 3, 9 = 3 + 3 + 3, 14 = 4 + 4 + 3 + 3). A lesson
/// never ends a stop's made cards with one or two (a card made later, or a level whose only
/// categories hold one or two cards, can still make a lesson that small: nothing else is there).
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

/// One stop on a level's path: the cards of one category to learn, with a neighbouring category
/// of one or two cards joined in. Reviewing what was learned is the Leitner bins' work, not the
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

  /// Its category ([courseCategoryKey]), the one with most cards when small ones joined it.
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

  /// Made cards not in the deck yet, in step order.
  List<CourseStep> get freshCards => [for (final step in contentCards) if (!_inDeck(step)) step];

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

/// A learn stop in the making: the cards of [category] (part [part]) and any small category
/// joined to it.
class _Chunk {
  _Chunk(this.category, this.part, this.cards);

  String category;
  int part;
  final List<CourseStep> cards;

  int get _own => cards.where((step) => courseCategoryKey(step.category) == category).length;

  /// Takes [other]'s cards; the category with more cards names the stop (the first on a tie).
  void absorb(_Chunk other) {
    if (other._own > _own) {
      category = other.category;
      part = other.part;
    }
    cards
      ..addAll(other.cards)
      ..sort(_byStep);
  }
}

int _byStep(CourseStep a, CourseStep b) {
  final order = a.step.compareTo(b.step);
  return order != 0 ? order : a.id.compareTo(b.id);
}

/// The path of one level: its cards grouped by category, a category of more than
/// [courseStopMaxCards] split into balanced stops; the stops in the order of their first card's
/// step; a category of at most [courseSmallCategoryCards] cards joined to the stop before it, else
/// (when it comes first, or that stop would pass [courseStopMaxCards]) to the stop after it, else
/// on its own with the small ones next to it.
List<CourseStop> coursePathStops(CourseLevel level) {
  final byCategory = <String, List<CourseStep>>{};
  for (final step in level.steps) {
    byCategory.putIfAbsent(courseCategoryKey(step.category), () => []).add(step);
  }
  final chunks = <(bool, _Chunk)>[
    for (final entry in byCategory.entries)
      for (final (i, cards) in courseSplitEvenly(entry.value, courseStopMaxCards).indexed)
        (
          entry.value.length <= courseSmallCategoryCards,
          _Chunk(entry.key, cards.length < entry.value.length ? i + 1 : 0, List.of(cards)),
        ),
  ]..sort((a, b) => _byStep(a.$2.cards.first, b.$2.cards.first));

  bool fits(_Chunk into, _Chunk other) => into.cards.length + other.cards.length <= courseStopMaxCards;
  final merged = <_Chunk>[];
  _Chunk? pending; // small categories waiting for the stop after them
  for (final (small, chunk) in chunks) {
    if (small) {
      if (pending == null && merged.isNotEmpty && fits(merged.last, chunk)) {
        merged.last.absorb(chunk);
      } else if (pending == null || fits(pending, chunk)) {
        pending == null ? pending = chunk : pending.absorb(chunk);
      } else {
        merged.add(pending);
        pending = chunk;
      }
      continue;
    }
    if (pending != null) {
      if (fits(chunk, pending)) {
        chunk.absorb(pending);
      } else {
        merged.add(pending);
      }
      pending = null;
    }
    merged.add(chunk);
  }
  if (pending != null) {
    if (merged.isNotEmpty && fits(merged.last, pending)) {
      merged.last.absorb(pending);
    } else {
      merged.add(pending);
    }
  }

  return [
    for (final (i, chunk) in merged.indexed)
      CourseStop(cefr: level.cefr, index: i, category: chunk.category, part: chunk.part, cards: chunk.cards),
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
  List<int> get newCardIds {
    final here = current;
    if (here == null) return const [];
    final fresh = here.freshCards;
    return [for (final step in fresh.take(courseLessonSizes(fresh.length).first)) step.id];
  }
}

/// The New lesson size the start card names while New has no cards (the path gives the size
/// otherwise: [CoursePath.newCardIds]).
const courseNewLessonSize = 4;
