import 'package:lfd_ui/lfd_ui.dart' show AboveTurningCards;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Widget that displays a report card at the end of a lesson
/// Shows summary statistics and detailed exercise performance
class LessonReportCardWidget extends StatefulWidget {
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

  @override
  State<LessonReportCardWidget> createState() => _LessonReportCardWidgetState();
}

class _LessonReportCardWidgetState extends State<LessonReportCardWidget> {
  /// Calculate summary statistics
  Map<String, dynamic> _calculateStats() {
    if (widget.performances.isEmpty) {
      return {
        'totalExercises': 0,
        'succeeded': 0,
        'neededHints': 0,
        'failed': 0,
        'totalDuration': Duration.zero,
      };
    }

    final totalExercises = widget.performances.length;
    final succeeded = widget.performances
        .where((p) => p.outcome == ExerciseOutcome.succeeded)
        .length;
    final neededHints = widget.performances
        .where((p) => p.outcome == ExerciseOutcome.neededHints)
        .length;
    final failed = widget.performances
        .where((p) => p.outcome == ExerciseOutcome.failed)
        .length;

    final totalDuration = widget.performances.fold<Duration>(
      Duration.zero,
      (sum, p) => sum + p.duration,
    );

    return {
      'totalExercises': totalExercises,
      'succeeded': succeeded,
      'neededHints': neededHints,
      'failed': failed,
      'totalDuration': totalDuration,
    };
  }

  String _formatDuration(Duration duration) {
    final seconds = duration.inSeconds;
    if (seconds < 60) {
      return '${seconds}s';
    } else {
      final minutes = seconds ~/ 60;
      final remainingSeconds = seconds % 60;
      if (minutes < 60) {
        return '${minutes}m ${remainingSeconds}s';
      } else {
        final hours = minutes ~/ 60;
        final remainingMinutes = minutes % 60;
        return '${hours}h ${remainingMinutes}m';
      }
    }
  }

  Map<String, Exercise> _exerciseById() {
    return {for (final exercise in widget.exercises) exercise.id: exercise};
  }

  List<ExercisePerformance> _needsReviewPerformances() {
    return widget.performances
        .where(
          (p) =>
              p.outcome == ExerciseOutcome.failed ||
              p.outcome == ExerciseOutcome.neededHints,
        )
        .toList();
  }

  static int _reviewOutcomeRank(ExerciseOutcome outcome) {
    switch (outcome) {
      case ExerciseOutcome.failed:
        return 2;
      case ExerciseOutcome.neededHints:
        return 1;
      case ExerciseOutcome.succeeded:
        return 0;
    }
  }

  Object _reviewDedupeKey(ExercisePerformance performance) {
    final conceptId = performance.conceptId;
    if (conceptId != null) return conceptId;
    return performance.exerciseId;
  }

  /// One review card per concept (or exercise when concept id is missing).
  List<ExercisePerformance> _deduplicatedNeedsReviewPerformances() {
    final needsReview = _needsReviewPerformances();
    final bestByKey = <Object, ExercisePerformance>{};

    for (final performance in needsReview) {
      final key = _reviewDedupeKey(performance);
      final existing = bestByKey[key];
      if (existing == null) {
        bestByKey[key] = performance;
        continue;
      }

      final performanceRank = _reviewOutcomeRank(performance.outcome);
      final existingRank = _reviewOutcomeRank(existing.outcome);
      if (performanceRank > existingRank ||
          (performanceRank == existingRank &&
              performance.startTime.isAfter(existing.startTime))) {
        bestByKey[key] = performance;
      }
    }

    final seenKeys = <Object>{};
    final deduplicated = <ExercisePerformance>[];
    for (final performance in needsReview) {
      final key = _reviewDedupeKey(performance);
      if (seenKeys.contains(key)) continue;
      seenKeys.add(key);
      deduplicated.add(bestByKey[key]!);
    }
    return deduplicated;
  }

  static void _addLanguageCode(List<String> out, String? raw) {
    final normalized = raw?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return;
    if (!out.contains(normalized)) out.add(normalized);
  }

  List<String> _languagesToShow(PairedDictionaryItem item) {
    final out = <String>[];
    _addLanguageCode(out, widget.learningLanguageCode);
    _addLanguageCode(out, widget.nativeLanguageCode);
    for (final card in item.cards) {
      _addLanguageCode(out, card.languageCode);
    }
    return out;
  }

  Map<String, bool> _languageVisibility(List<String> codes) =>
      {for (final c in codes) c: true};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final stats = _calculateStats();
    final exerciseById = _exerciseById();
    final needsReview = _deduplicatedNeedsReviewPerformances();
    final languages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    final languagesWithGender = languages
        .where((l) => l.hasGender)
        .map((l) => l.code.toLowerCase())
        .toSet();
    final languagesWithMultipleArticles = languages
        .where((l) => l.hasMultipleArticles)
        .map((l) => l.code.toLowerCase())
        .toSet();
    final reviewCards = <Widget>[];
    for (final performance in needsReview) {
      final exercise = exerciseById[performance.exerciseId];
      if (exercise == null) {
        reviewCards.add(_buildUnavailableReviewCard(context, performance));
        continue;
      }
      final item = PairedDictionaryItem.tryFromWorkoutConcept(exercise.concept);
      if (item == null) {
        reviewCards.add(_buildUnavailableReviewCard(context, performance));
        continue;
      }
      final languagesToShow = _languagesToShow(item);
      if (languagesToShow.length < 2) {
        reviewCards.add(_buildUnavailableReviewCard(context, performance));
        continue;
      }
      reviewCards.add(
        DictionaryItemWidget(
          key: ValueKey('lesson_report_${item.conceptId}'),
          item: item,
          sourceLanguageCode: widget.nativeLanguageCode,
          targetLanguageCode: widget.learningLanguageCode,
          languagesWithGender: languagesWithGender,
          languagesWithMultipleArticles: languagesWithMultipleArticles,
          languageVisibility: _languageVisibility(languagesToShow),
          languagesToShow: languagesToShow,
          allItems: [item],
          showLongPressActions: false,
          showActionButtons: false,
          editEnabled: false,
          editDisabledMessage: '',
          onEditPressed: () {},
          learnEnabled: false,
          learnDisabledMessage: '',
          onLearnPressed: () {},
          reportEnabled: false,
          reportDisabledMessage: '',
          onReportPressed: () {},
          useHubScrollableFaces: true,
          flashcardFacePair: DictionaryFlashcardFacePair.testing,
          autoPlayImmersionFaceAudio: true,
          enableHorizontalFlipDrag: true,
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 92),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
                                    ?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _buildCompactSummaryCard(context, stats),
                          const SizedBox(height: 4),
                          if (needsReview.isEmpty)
                            _buildDictionaryStyleCard(
                              context,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 30),
                                child: Column(
                                  children: [
                                    const SizedBox(height: 10),
                                    Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.green.withValues(alpha: 0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.emoji_events_outlined,
                                        color: Colors.green,
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(height: 22),
                                    Text(
                                      l10n.learnReportPerfectLessonMessage,
                                      style:
                                          Theme.of(context).textTheme.bodyLarge,
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (needsReview.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'Needs Review',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...reviewCards,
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
                    onPressed: widget.onDone,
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

  /// Build dictionary-style card container
  Widget _buildDictionaryStyleCard(
    BuildContext context, {
    required Widget child,
    bool includeOuterVerticalPadding = true,
  }) {
    final card = Container(
        margin: const EdgeInsets.symmetric(horizontal: 0.0),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
            width: 1,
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
        child: child,
      );

    if (!includeOuterVerticalPadding) return card;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: card,
    );
  }

  /// Build compact summary card
  Widget _buildCompactSummaryCard(
      BuildContext context, Map<String, dynamic> stats) {
    return _buildDictionaryStyleCard(
      context,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Summary',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            // Total exercises
            Row(
              children: [
                Icon(
                  Icons.quiz_outlined,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Total exercises: ',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.7),
                      ),
                ),
                Text(
                  '${stats['totalExercises']}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Exercises breakdown: succeeded, hinted, failed
            Row(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      _buildOutcomeChipWithLabel(
                        context,
                        'succeeded',
                        '${stats['succeeded']}',
                        Colors.green,
                      ),
                      _buildOutcomeChipWithLabel(
                        context,
                        'hinted',
                        '${stats['neededHints']}',
                        Colors.orange,
                      ),
                      _buildOutcomeChipWithLabel(
                        context,
                        'failed',
                        '${stats['failed']}',
                        Colors.red,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Total time
            Row(
              children: [
                Icon(
                  Icons.timer_outlined,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Total time: ',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.7),
                      ),
                ),
                Text(
                  _formatDuration(stats['totalDuration']),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Build outcome chip with label for exercises breakdown display
  Widget _buildOutcomeChipWithLabel(
      BuildContext context, String label, String value, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: AppTypography.scaleFontSize(14),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.7),
              ),
        ),
      ],
    );
  }

  Widget _buildUnavailableReviewCard(
    BuildContext context,
    ExercisePerformance performance,
  ) {
    final label = performance.conceptTerm?.trim().isNotEmpty == true
        ? performance.conceptTerm!.trim()
        : 'Card unavailable';
    return Padding(
      padding: EdgeInsets.fromLTRB(
        kDictionaryCardHorizontalMargin,
        0,
        kDictionaryCardHorizontalMargin,
        kDictionaryCardVerticalGutter.bottom,
      ),
      child: _buildDictionaryStyleCard(
        context,
        includeOuterVerticalPadding: false,
        child: Padding(
          padding: const EdgeInsets.all(14.0),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.orange),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
