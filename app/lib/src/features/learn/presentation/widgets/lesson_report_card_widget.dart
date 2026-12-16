import 'package:lfd_ui/lfd_ui.dart' show AboveTurningCards;
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/discovery_summary_tile_grid.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Report shown at the end of a lesson: the score (exercises correct out of
/// exercises done), then the lesson's cards as compact turnable tiles, two per
/// row. Cards with a mistake or a hint come first under "Review"; the cards
/// answered right every time follow under "Others" (or under "Review" when no
/// card had a mistake or hint).
class LessonReportCardWidget extends StatelessWidget {
  final List<ExercisePerformance> performances;
  final List<Exercise> exercises;
  final String? nativeLanguageCode;
  final String? learningLanguageCode;
  final VoidCallback onDone;

  const LessonReportCardWidget({
    super.key,
    required this.performances,
    required this.exercises,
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final total = performances.length;
    final succeeded = performances
        .where((p) => p.outcome == ExerciseOutcome.succeeded)
        .length;
    final cards = _splitCards();
    final hasReview = cards.review.isNotEmpty;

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
                      _buildGrid(cards.review),
                    ],
                    if (cards.correct.isNotEmpty) ...[
                      _buildSectionTitle(
                        context,
                        hasReview
                            ? l10n.learnReportOthersSection
                            : l10n.learnReportReviewSection,
                      ),
                      _buildGrid(cards.correct),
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
                    child: const Text('Done'),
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
