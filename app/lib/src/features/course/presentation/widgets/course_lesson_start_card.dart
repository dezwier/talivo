import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Course tab's lesson start, the Learn tab's cards: New (the next cards of the current stop),
/// Review (the due cards) and Practice (cards of the deck), with their counts from the board.
/// A lesson with nothing to ask is disabled and says why. While the current stop is a practice
/// stop, New waits ("Practice first") and Practice is that stop's practice.
class CourseLessonStartCard extends StatelessWidget {
  const CourseLessonStartCard({
    super.key,
    required this.counts,
    required this.onStart,
    this.starting,
    this.refreshing = false,
  });

  final CourseLessonCounts counts;

  /// Null: no lesson can start (signed out, a lesson on screen).
  final ValueChanged<CourseLessonKind>? onStart;

  /// The lesson whose cards are loading.
  final CourseLessonKind? starting;

  /// The board reloads after a lesson: the counts pulse.
  final bool refreshing;

  static const cardKey = 'course-lesson-start';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final start = onStart;
    final learnSubtitle = switch (counts.newBlocked) {
      CourseNewBlocked.comingSoon => l10n.courseLessonNewComingSoon,
      CourseNewBlocked.allInDeck => l10n.courseLessonNewAllInDeck,
      CourseNewBlocked.practiceFirst => l10n.courseLessonNewPracticeFirst,
      null => null,
    };
    final deck = counts.deckCardIds.length;
    final stopPractice = counts.practiceStopCardIds.length;
    return KeyedSubtree(
      key: const ValueKey<String>(cardKey),
      child: LearnHubSessionCards(
        dueCount: counts.dueCount,
        // Waiting for a practice stop, New has nothing to offer yet.
        newAvailableCount: counts.newBlocked == CourseNewBlocked.practiceFirst ? 0 : counts.freshCount,
        practiceEligibleCount: deck,
        masteredFraction: counts.masteredFraction,
        canStart: start != null,
        startingScenario: starting?.scenario,
        countsRefreshing: refreshing,
        // New learns what is left of the current stop: its title counts those.
        newLessonSize: counts.canLearn ? counts.newCardIds.length : courseNewLessonSize,
        learnSubtitle: learnSubtitle,
        practiceSubtitle: stopPractice > 0
            ? l10n.courseLessonPracticeStop(stopPractice)
            : deck > 0
                ? l10n.courseLessonPracticeDeck(deck)
                : l10n.courseLessonPracticeEmpty,
        onReview: start == null ? null : () => start(CourseLessonKind.review),
        onLearn: start == null ? null : () => start(CourseLessonKind.learn),
        onPractice: start == null ? null : () => start(CourseLessonKind.practice),
      ),
    );
  }
}
