import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Course tab's today card when it has no path to show ([CoursePathStrip] needs a stop with a
/// made card): the Learn tab's card ([LearnHubSessionCards]) with the board's counts, New, Review
/// (the due cards) and Practice (cards of the deck). A lesson with nothing to ask is disabled and
/// says why.
class CourseLessonStartCard extends StatelessWidget {
  const CourseLessonStartCard({
    super.key,
    required this.counts,
    required this.onStart,
    this.starting,
    this.refreshing = false,
    this.newAndReviewWait = false,
  });

  final CourseLessonCounts counts;

  /// Null: no lesson can start (signed out, a lesson on screen).
  final ValueChanged<CourseLessonKind>? onStart;

  /// The lesson whose cards are loading.
  final CourseLessonKind? starting;

  /// The board reloads after a lesson: the counts pulse.
  final bool refreshing;

  /// New and Review are off and say they need a connection.
  final bool newAndReviewWait;

  static const cardKey = 'course-lesson-start';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final start = onStart;
    final learnSubtitle = switch (counts.newBlocked) {
      CourseNewBlocked.comingSoon => l10n.courseLessonNewComingSoon,
      CourseNewBlocked.allInDeck => l10n.courseLessonNewAllInDeck,
      CourseNewBlocked.premium => l10n.premiumUnlock(counts.premiumLevel!),
      CourseNewBlocked.filtered => l10n.rulesFilterNoMatch,
      null => null,
    };
    final deck = counts.deckCardIds.length;
    final toPractise = counts.practiceCardIds.length;
    return KeyedSubtree(
      key: const ValueKey<String>(cardKey),
      child: LearnHubSessionCards(
        dueCount: counts.dueCount,
        newAvailableCount: counts.freshCount,
        practiceEligibleCount: toPractise,
        masteredFraction: counts.masteredFraction,
        started: deck > 0 || counts.dueCount > 0,
        canStart: start != null,
        startingScenario: starting?.scenario,
        countsRefreshing: refreshing,
        newWaits: newAndReviewWait,
        reviewWaits: newAndReviewWait,
        // New learns what is left of the current stop: its title counts those.
        newLessonSize: counts.canLearn ? counts.newCardIds.length : courseNewLessonSize,
        learnSubtitle: learnSubtitle,
        practiceSubtitle:
            toPractise > 0 ? l10n.courseLessonPracticeDeck(toPractise) : l10n.courseLessonPracticeEmpty,
        onReview: start == null ? null : () => start(CourseLessonKind.review),
        onLearn: start == null ? null : () => start(CourseLessonKind.learn),
        onPractice: start == null ? null : () => start(CourseLessonKind.practice),
      ),
    );
  }
}
