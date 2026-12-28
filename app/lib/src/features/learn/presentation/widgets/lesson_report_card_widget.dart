import 'package:lfd_ui/lfd_ui.dart' show AboveTurningCards;
import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/clear_of_bottom_bar.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_deck_tile.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/word_card_tile.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_answer.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_board_tile.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Report shown at the end of a lesson: the score (exercises correct out of
/// exercises done), then the lesson's cards as the small cards of their Cards tab's grid, as
/// large as there ([WordCardTile], [TheoryDeckTile], [SymbolBoardTile]); a word has its native
/// side in front so the learner can test themselves again. Cards with a mistake or a hint come
/// first under "Review"; the cards answered right every time follow under "Others" (or under
/// "Review" when no card had a mistake or hint). Theory cards of the lesson ([theoryAnswers])
/// stand in the same sections; their questions count in the score. So do the lesson's symbols
/// ([symbolAnswers]); every answer on one but its discovery counts.
class LessonReportCardWidget extends StatelessWidget {
  final List<ExercisePerformance> performances;
  final List<Exercise> exercises;
  final List<TheoryAnswer> theoryAnswers;
  final List<SymbolAnswer> symbolAnswers;

  /// The board a symbols lesson was built from: its symbols are dressed and sized as on it.
  final SymbolBoard? symbolBoard;
  final String? nativeLanguageCode;
  final String? learningLanguageCode;
  final VoidCallback onDone;

  const LessonReportCardWidget({
    super.key,
    required this.performances,
    required this.exercises,
    this.theoryAnswers = const [],
    this.symbolAnswers = const [],
    this.symbolBoard,
    required this.nativeLanguageCode,
    required this.learningLanguageCode,
    required this.onDone,
    this.kind = CardKind.words,
  });

  /// The kind of the lesson's cards: they show as on that kind's Cards grid.
  final CardKind kind;

  static bool _needsReview(ExerciseOutcome outcome) =>
      outcome == ExerciseOutcome.failed ||
      outcome == ExerciseOutcome.neededHints;

  /// One key per card: its concept, or the exercise when it has no concept id.
  static Object _cardKey(ExercisePerformance performance) =>
      performance.conceptId ?? performance.exerciseId;

  /// The lesson's cards in the order first met, split into those with at
  /// least one mistake or hint and those answered right every time.
  ({List<PairedDictionaryItem> review, List<PairedDictionaryItem> correct})
      _splitCards() {
    final exerciseById = {for (final e in exercises) e.id: e};
    final order = <Object>[];
    final itemByKey = <Object, PairedDictionaryItem>{};
    final reviewKeys = <Object>{};

    for (final performance in performances) {
      final key = _cardKey(performance);
      if (_needsReview(performance.outcome)) reviewKeys.add(key);
      if (itemByKey.containsKey(key)) continue;
      final exercise = exerciseById[performance.exerciseId];
      if (exercise == null) continue;
      final item = PairedDictionaryItem.tryFromWorkoutConcept(exercise.concept);
      if (item == null) continue;
      itemByKey[key] = item;
      order.add(key);
    }

    final review = <PairedDictionaryItem>[];
    final correct = <PairedDictionaryItem>[];
    for (final key in order) {
      (reviewKeys.contains(key) ? review : correct).add(itemByKey[key]!);
    }
    return (review: review, correct: correct);
  }

  /// The lesson's theory cards in the order first answered, split as [_splitCards] splits words.
  ({List<TheoryCard> review, List<TheoryCard> correct}) _splitTheoryCards() {
    final cardById = {
      for (final e in exercises)
        if (e.theoryCard != null) e.theoryCard!.id: e.theoryCard!,
    };
    final order = <TheoryCard>[];
    final reviewIds = <int>{};
    for (final answer in theoryAnswers) {
      final card = cardById[answer.cardId];
      if (card == null) continue;
      if (answer.result != TheoryResult.success) reviewIds.add(card.id);
      if (!order.any((c) => c.id == card.id)) order.add(card);
    }
    return (
      review: [
        for (final c in order)
          if (reviewIds.contains(c.id)) c
      ],
      correct: [
        for (final c in order)
          if (!reviewIds.contains(c.id)) c
      ],
    );
  }

  /// The lesson's symbols in the order first answered, split as [_splitCards] splits words.
  ({List<SymbolCard> review, List<SymbolCard> correct}) _splitSymbols() {
    final byKey = {
      for (final e in exercises)
        if (e.symbolTask != null) e.symbolTask!.card.key: e.symbolTask!.card,
    };
    final order = <String>[];
    final reviewKeys = <String>{};
    for (final answer in symbolAnswers) {
      if (!byKey.containsKey(answer.symbolKey)) continue;
      if (!answer.succeeded) reviewKeys.add(answer.symbolKey);
      if (!order.contains(answer.symbolKey)) order.add(answer.symbolKey);
    }
    return (
      review: [
        for (final key in order)
          if (reviewKeys.contains(key)) byKey[key]!
      ],
      correct: [
        for (final key in order)
          if (!reviewKeys.contains(key)) byKey[key]!
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      // Its buttons stay above Apple's floating tab bar.
      ClearOfBottomBar(child: Builder(builder: _content));

  Widget _content(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // A theory card's discovery is not an exercise answered: its questions are.
    final questions = theoryAnswers
        .where((a) => a.exerciseType == TheoryExerciseType.question)
        .toList();
    // Nor is a symbol's discovery.
    final symbolTries = symbolAnswers
        .where((a) => a.exerciseType != SymbolExerciseType.discovery)
        .toList();
    final total = performances.length + questions.length + symbolTries.length;
    final succeeded = performances
            .where((p) => p.outcome == ExerciseOutcome.succeeded)
            .length +
        questions.where((a) => a.result == TheoryResult.success).length +
        symbolTries.where((a) => a.succeeded).length;
    final cards = _splitCards();
    final theory = _splitTheoryCards();
    final symbols = _splitSymbols();
    final hasReview = cards.review.isNotEmpty ||
        theory.review.isNotEmpty ||
        symbols.review.isNotEmpty;
    final hasCorrect = cards.correct.isNotEmpty ||
        theory.correct.isNotEmpty ||
        symbols.correct.isNotEmpty;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.school_rounded,
                          size: 24,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Lesson Report',
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _buildScoreCard(
                      context,
                      l10n,
                      succeeded: succeeded,
                      total: total,
                      perfect: total > 0 && succeeded == total,
                    ),
                    if (hasReview) ...[
                      _buildSectionTitle(
                          context, l10n.learnReportReviewSection),
                      if (cards.review.isNotEmpty) _buildGrid(cards.review),
                      _buildTheoryList(theory.review),
                      _buildSymbolTiles(symbols.review),
                    ],
                    if (hasCorrect) ...[
                      _buildSectionTitle(
                        context,
                        hasReview
                            ? l10n.learnReportOthersSection
                            : l10n.learnReportReviewSection,
                      ),
                      if (cards.correct.isNotEmpty) _buildGrid(cards.correct),
                      _buildTheoryList(theory.correct),
                      _buildSymbolTiles(symbols.correct),
                    ],
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: SafeArea(
                top: false,
                // In front of a turning card, like the floating buttons.
                child: AboveTurningCards(
                  child: FilledButton(
                    onPressed: onDone,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: Text(l10n.learnFinishLesson),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Rows of a Cards grid: [tiles] in rows of [columnsFor] across, [heightFor] high. Rows, not
  /// a grid view: a turning tile is clipped to the nearest scroll view, which must be the page's.
  static Widget _rows(
    List<Widget> tiles, {
    required int Function(double width) columnsFor,
    required double Function(double cellWidth) heightFor,
    double spacing = CardTileRow.defaultSpacing,
  }) {
    if (tiles.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: CardTileRow.defaultSpacing),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = columnsFor(constraints.maxWidth);
          final height = heightFor(CardTileRow.cellWidth(constraints.maxWidth, columns, spacing: spacing));
          return Column(
            children: [
              for (var start = 0; start < tiles.length; start += columns)
                Padding(
                  padding: EdgeInsets.only(top: start == 0 ? 0 : spacing),
                  child: CardTileRow(
                    columns: columns,
                    height: height,
                    spacing: spacing,
                    children: tiles.skip(start).take(columns).toList(),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// The words, as the Words grid shows them in its test view: the native word in front.
  Widget _buildGrid(List<PairedDictionaryItem> items) => _rows(
        [
          for (final item in items)
            WordCardTile(
              item: item,
              nativeLanguage: nativeLanguageCode,
              learningLanguage: learningLanguageCode,
              // A lesson's cards do not say their kind: the lesson's.
              kind: kind,
              test: true,
              onTap: null,
            ),
        ],
        columnsFor: (width) => WordCardTile.columnsFor(width, kind),
        heightFor: WordCardTile.heightFor,
      );

  /// The symbols, as the Symbols grid shows them; one the lesson just taught is not faint.
  Widget _buildSymbolTiles(List<SymbolCard> cards) {
    final columns = SymbolBoardTile.columnsFor(symbolBoard);
    return _rows(
      [
        for (final card in cards)
          LayoutBuilder(
            builder: (context, cell) => SymbolBoardTile(
              board: symbolBoard,
              card: card,
              height: cell.maxHeight,
              dimmed: false,
              onTap: null,
            ),
          ),
      ],
      columnsFor: (_) => columns,
      heightFor: SymbolBoardTile.cellHeight,
      spacing: SymbolBoardTile.gap,
    );
  }

  /// The rules, as the Theory grid shows them.
  Widget _buildTheoryList(List<TheoryCard> cards) => _rows(
        [
          for (final card in cards)
            TheoryDeckTile(step: CourseStep.ofCard(card), card: card, pending: false, onTap: null),
        ],
        columnsFor: CardTileRow.columnsFor,
        heightFor: (_) => TheoryDeckTile.height,
      );

  Widget _buildSectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Text(
        title,
        textAlign: TextAlign.center,
        style: Theme.of(context)
            .textTheme
            .titleMedium
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildScoreCard(
    BuildContext context,
    AppLocalizations l10n, {
    required int succeeded,
    required int total,
    required bool perfect,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 14,
            spreadRadius: 0.5,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            '$succeeded/$total',
            key: const ValueKey('lesson_report_score'),
            textAlign: TextAlign.center,
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: perfect ? Colors.green : theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.learnReportExercisesCorrect,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
          if (perfect) ...[
            const SizedBox(height: 12),
            Text(
              l10n.learnReportPerfectLessonMessage,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ],
      ),
    );
  }
}
