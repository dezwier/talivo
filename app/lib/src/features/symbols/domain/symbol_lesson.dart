import 'dart:math';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/domain/leitner_tally.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_answer.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';

/// The lessons the Symbols hub starts, as the Learn tab's: New, Review and Practice.
enum SymbolLessonKind {
  /// The next symbols not in the deck: seen, matched, traced, then drawn.
  learn('new', LessonScenario.newCards),

  /// The due symbols: read, then drawn.
  review('learned', LessonScenario.reviewCards),

  /// Symbols still being learned (in the deck, not due, not graduated), read and drawn; their
  /// Leitner bins stay as they are.
  practice('practice', LessonScenario.practiceCards);

  const SymbolLessonKind(this.apiKind, this.scenario);

  /// The lesson's `kind` for `POST /lessons/complete`.
  final String apiKind;
  final LessonScenario scenario;
}

/// How many new symbols a lesson teaches, as a lesson of new words.
const symbolNewLessonSize = 4;

/// How many symbols a Review or Practice lesson asks at most.
const symbolReviewLessonSize = 10;

/// How many answers a match exercise offers.
const symbolMatchOptions = 4;

/// Up to this bin a review draws over the faint symbol; from the next on, from memory.
const symbolGuidedUpToBin = 2;

/// What a symbol exercise is about ([Exercise.symbolTask]).
class SymbolTask {
  const SymbolTask({required this.card, this.cards = const [], this.toSound = false, this.look});

  /// The symbol asked (a summary: its first).
  final SymbolCard card;

  /// A summary's symbols; a match's answers to pick from, [card] among them.
  final List<SymbolCard> cards;

  /// A match: true shows the symbol and asks its sound, false says the sound and asks the symbol.
  final bool toSound;

  /// How [card]'s card is dressed when the exercise shows it; null: plainly.
  final SymbolCardLook? look;
}

/// What the hub's start card offers, read from the board.
class SymbolLessonCounts {
  const SymbolLessonCounts({
    required this.newCards,
    required this.freshCards,
    required this.dueCards,
    required this.deckCards,
    required this.masteredFraction,
  });

  /// From the decks of [deckKeys] (null: every deck of [whole]), as the filter picks them: New
  /// takes the next symbols of the first of them that has any left, Review and Practice go over
  /// all of them.
  factory SymbolLessonCounts.of(SymbolBoard whole, {Set<String>? deckKeys}) {
    final board = whole.only(deckKeys);
    final all = board.symbols.toList();
    final picked = symbolDeckToLearn(board);
    final fresh = [
      for (final card in picked?.symbols ?? const <SymbolCard>[])
        if (!card.inDeck) card,
    ];
    return SymbolLessonCounts(
      newCards: fresh.take(symbolNewLessonSize).toList(),
      freshCards: [for (final card in all) if (!card.inDeck) card],
      dueCards: [for (final card in all) if (card.inDeck && card.due) card],
      deckCards: [for (final card in all) if (card.inDeck) card],
      masteredFraction: all.isEmpty ? 0 : all.where((card) => card.graduated).length / all.length,
    );
  }

  static const empty =
      SymbolLessonCounts(newCards: [], freshCards: [], dueCards: [], deckCards: [], masteredFraction: 0);

  /// The symbols of the next New lesson, in teaching order.
  final List<SymbolCard> newCards;

  /// Symbols of the picked decks not learned yet, in the order the New lessons take them.
  final List<SymbolCard> freshCards;
  int get freshCount => freshCards.length;
  final List<SymbolCard> dueCards;
  final List<SymbolCard> deckCards;

  /// The due symbols in the order Review asks them: the lowest bins first, within a bin as the board
  /// has them.
  List<SymbolCard> get reviewOrder {
    final bins = {for (final card in dueCards) card.leitnerBin}.toList()..sort();
    return [
      for (final bin in bins)
        for (final card in dueCards)
          if (card.leitnerBin == bin) card,
    ];
  }

  /// The symbols Practice picks from: in the deck and still being learned (not due for review,
  /// not graduated), as the Words' practice.
  List<SymbolCard> get practiceCards => [
        for (final card in deckCards)
          if (!card.due && !card.graduated) card,
      ];
  final double masteredFraction;
}

/// The symbols whose sound the next lessons need: the next 20 new ones, the 50 due ones
/// Review asks first and up to 100 to practise; not the silent ones.
List<SymbolCard> symbolsToHearNext(SymbolLessonCounts counts) => [
      for (final card in [
        ...counts.freshCards.take(20),
        ...counts.reviewOrder.take(50),
        ...counts.practiceCards.take(100),
      ])
        if (!card.silent) card,
    ];

/// The deck New learns from when none is picked: the first with a symbol left to learn.
SymbolDeck? symbolDeckToLearn(SymbolBoard board) {
  for (final deck in board.decks) {
    if (deck.symbols.any((card) => !card.inDeck)) return deck;
  }
  return board.decks.isEmpty ? null : board.decks.first;
}

/// The symbols a [kind] lesson is about: the next new ones, the due ones (oldest bins first), or
/// symbols still being learned at random.
List<SymbolCard> symbolLessonCards(SymbolLessonKind kind, SymbolLessonCounts counts, {Random? random}) =>
    switch (kind) {
      SymbolLessonKind.learn => counts.newCards,
      SymbolLessonKind.review => counts.reviewOrder.take(symbolReviewLessonSize).toList(),
      SymbolLessonKind.practice =>
        (counts.practiceCards..shuffle(random ?? Random())).take(symbolReviewLessonSize).toList(),
    };

/// The answers of a match on [card]: itself and up to three others that neither look nor sound
/// the same, the lesson's own symbols ([lesson]) first, then its neighbours in [pool] (its row,
/// then its deck); shuffled.
List<SymbolCard> symbolMatchChoices(
  SymbolCard card, {
  required List<SymbolCard> lesson,
  required List<SymbolCard> pool,
  Random? random,
}) {
  final rnd = random ?? Random();
  final picked = <SymbolCard>[card];
  bool fits(SymbolCard other) =>
      picked.every((p) => p.key != other.key && p.symbol != other.symbol && p.sound != other.sound);
  void take(Iterable<SymbolCard> from) {
    for (final other in List.of(from)..shuffle(rnd)) {
      if (picked.length >= symbolMatchOptions) return;
      if (fits(other)) picked.add(other);
    }
  }

  take(lesson);
  take(pool.where((other) => other.deckKey == card.deckKey && other.groupKey == card.groupKey));
  take(pool.where((other) => other.deckKey == card.deckKey && other.kind == card.kind));
  take(pool.where((other) => other.deckKey == card.deckKey));
  take(pool);
  return picked..shuffle(rnd);
}

/// The exercises of a [kind] lesson on [cards], in order. [pool] is every symbol of the language
/// (wrong answers of a match come from it); [board] dresses the cards the exercises show.
///
/// New: each symbol's discovery, a summary of them, then for each its sound to its symbol, its
/// symbol to its sound, tracing it over the faint symbol, and drawing it from memory. Review and
/// Practice: each symbol read (symbol to sound), then drawn: over the faint symbol up to bin
/// [symbolGuidedUpToBin], from memory after that. A symbol that is [SymbolCard.traceOnly] is
/// traced wherever another is drawn from memory.
List<Exercise> symbolLessonExercises(
  List<SymbolCard> cards, {
  required SymbolLessonKind kind,
  required List<SymbolCard> pool,
  SymbolBoard? board,
  Random? random,
}) {
  final rnd = random ?? Random();
  SymbolCardLook? look(SymbolCard card) => board == null ? null : SymbolCardLook.of(board, card);
  final seen = <String>{};
  final unique = [for (final card in cards) if (seen.add(card.key)) card];
  if (unique.isEmpty) return const [];
  List<SymbolCard> mixed() => List.of(unique)..shuffle(rnd);
  Exercise match(SymbolCard card, {required bool toSound}) => Exercise.symbol(
        ExerciseType.symbolMatch,
        SymbolTask(
          card: card,
          cards: symbolMatchChoices(card, lesson: unique, pool: pool, random: rnd),
          toSound: toSound,
          look: look(card),
        ),
      );
  if (kind == SymbolLessonKind.learn) {
    return [
      for (final card in unique) Exercise.symbol(ExerciseType.symbolDiscovery, SymbolTask(card: card, look: look(card))),
      if (unique.length > 1)
        Exercise.symbol(ExerciseType.symbolSummary, SymbolTask(card: unique.first, cards: unique)),
      for (final card in mixed()) match(card, toSound: false),
      for (final card in mixed()) match(card, toSound: true),
      for (final card in unique) Exercise.symbol(ExerciseType.symbolTrace, SymbolTask(card: card, look: look(card))),
      for (final card in mixed())
        Exercise.symbol(card.traceOnly ? ExerciseType.symbolTrace : ExerciseType.symbolDraw, SymbolTask(card: card, look: look(card))),
    ];
  }
  final order = mixed();
  return [
    for (final card in order) match(card, toSound: true),
    for (final card in order.reversed)
      Exercise.symbol(
        card.traceOnly || card.leitnerBin <= symbolGuidedUpToBin ? ExerciseType.symbolTrace : ExerciseType.symbolDraw,
        SymbolTask(card: card, look: look(card)),
      ),
  ];
}

/// The answer symbol exercise [exercise] records for [outcome]; null for any other exercise and
/// for a summary. A discovery is always a success: the symbol was seen.
SymbolAnswer? symbolAnswerFor(
  Exercise exercise,
  ExerciseOutcome outcome, {
  required String languageCode,
  required DateTime start,
  required DateTime end,
}) {
  final task = exercise.symbolTask;
  final type = switch (exercise.type) {
    ExerciseType.symbolDiscovery => SymbolExerciseType.discovery,
    ExerciseType.symbolMatch => SymbolExerciseType.match,
    ExerciseType.symbolTrace => SymbolExerciseType.trace,
    ExerciseType.symbolDraw => SymbolExerciseType.draw,
    _ => null,
  };
  if (task == null || type == null) return null;
  return SymbolAnswer(
    languageCode: languageCode,
    symbolKey: task.card.key,
    exerciseType: type,
    result: type == SymbolExerciseType.discovery
        ? 'success'
        : switch (outcome) {
            ExerciseOutcome.succeeded => 'success',
            ExerciseOutcome.neededHints => 'hint',
            ExerciseOutcome.failed => 'fail',
          },
    startTime: start,
    endTime: end,
  );
}

/// The symbols' Leitner bins, for the bins chart, with the board's settings.
LeitnerDistribution symbolLeitnerDistribution(SymbolBoard board) => leitnerTally<SymbolCard>(
      board.symbols,
      binOf: (card) => card.leitnerBin,
      isDue: (card) => card.inDeck && card.due,
      languageCode: board.learningLanguage,
      settings: board.leitner,
    );

/// The symbols of [bin], in teaching order.
List<SymbolCard> symbolBinCards(SymbolBoard board, int bin) =>
    [for (final card in board.symbols) if (card.leitnerBin == bin) card];
