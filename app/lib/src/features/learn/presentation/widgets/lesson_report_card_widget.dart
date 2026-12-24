import 'package:lfd_ui/lfd_ui.dart' show AboveTurningCards;
import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/clear_of_bottom_bar.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/discovery_summary_tile_grid.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_answer.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_tile.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Report shown at the end of a lesson: the score (exercises correct out of
/// exercises done), then the lesson's cards as compact turnable tiles, two per
/// row, the native word in front so the learner can test themselves again. Cards with a mistake or a hint come first under "Review"; the cards
/// answered right every time follow under "Others" (or under "Review" when no
/// card had a mistake or hint). Theory cards of the lesson ([theoryAnswers]) are listed
/// by their title in the same sections; their questions count in the score. So are the lesson's
/// symbols ([symbolAnswers]), as tiles; every answer on one but its discovery counts.
class LessonReportCardWidget extends StatelessWidget {
  final List<ExercisePerformance> performances;
  final List<Exercise> exercises;
  final List<TheoryAnswer> theoryAnswers;
  final List<SymbolAnswer> symbolAnswers;
  final String? nativeLanguageCode;
  final String? learningLanguageCode;
  final VoidCallback onDone;

  const LessonReportCardWidget({
    super.key,
    required this.performances,
    required this.exercises,
    this.theoryAnswers = const [],
    this.symbolAnswers = const [],
    required this.nativeLanguageCode,
    required this.learningLanguageCode,
    required this.onDone,
  });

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

  Widget _buildGrid(List<PairedDictionaryItem> items) {
    return DiscoverySummaryTileGrid(
      items: items,
      nativeLanguage: nativeLanguageCode,
      learningLanguage: learningLanguageCode,
      nativeFirst: true,
    );
  }

  Widget _buildSymbolTiles(List<SymbolCard> cards) {
    if (cards.isEmpty) return const SizedBox.shrink();
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [for (final card in cards) SymbolTile(card: card)],
    );
  }

  Widget _buildTheoryList(List<TheoryCard> cards) {
    if (cards.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final card in cards)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _TheoryReportTile(card: card),
          ),
      ],
    );
  }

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

/// A theory card in the report: its image (or a book) and its title.
class _TheoryReportTile extends StatelessWidget {
  const _TheoryReportTile({required this.card});

  final TheoryCard card;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final title =
        card.content.title.isNotEmpty ? card.content.title : card.name;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox.square(
              dimension: 44,
              child: ColoredBox(
                color: scheme.primaryContainer.withValues(alpha: 0.7),
                child: Icon(Icons.menu_book_rounded,
                    size: 22, color: scheme.onPrimaryContainer),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w600),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
