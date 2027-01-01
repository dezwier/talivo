import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/course_strip.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_category_visuals.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_path_strip.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_today_actions.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Course hub's today card: the current stop with the stops around it, as tokens of the board
/// with their names, under "A1 · stop 4 of 9", then today's lessons as on the Learn tab
/// ([LearnHubSessionCards]): one main button, Review when cards are due, else New (the New lesson
/// of the current stop; without a new card it is off and says why, or
/// opens Premium when that is what the next cards take), and the other two in a band
/// along the bottom. Until a card is in the deck there is nothing to review or practise: the band
/// is left out. A tap elsewhere on the card opens the whole board ([onTap]).
class CoursePathStrip extends StatelessWidget {
  const CoursePathStrip({
    super.key,
    required this.window,
    required this.isLocked,
    required this.counts,
    this.onTap,
    this.onStart,
    this.starting,
    this.refreshing = false,
    this.newAndReviewWait = false,
  });

  final CourseStripWindow window;
  final bool Function(CourseStop stop) isLocked;

  /// The board's lesson counts: what each lesson brings, or why New brings nothing.
  final CourseLessonCounts counts;

  final VoidCallback? onTap;

  /// Null: no lesson can start (signed out, a lesson on screen).
  final ValueChanged<CourseLessonKind>? onStart;

  /// The lesson whose cards are loading.
  final CourseLessonKind? starting;

  /// The board reloads after a lesson: the counts pulse, the lessons stay on until it knows.
  final bool refreshing;

  /// New and Review are off and say they need a connection.
  final bool newAndReviewWait;

  static const stripKey = 'course-path-strip';
  static const learnKey = 'course-path-learn';
  static const reviewKey = 'course-path-review';
  static const learnCellKey = 'course-today-learn';
  static const reviewCellKey = 'course-today-review';
  static const practiceCellKey = 'course-today-practice';

  static String stopKey(String stopKey) => 'course-strip-stop-$stopKey';

  /// The card's height without its band of other lessons, and with it, for the hub's loading
  /// skeleton.
  static const mainHeight = 198.3;
  static const height = mainHeight + LearnHubTodayActions.minHeight + 1;

  static const _stopSize = 40.0;
  static const _hereSize = 52.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final w = window.window;
    final start = onStart;
    final idle = start != null && starting == null;
    final deck = counts.deckCardIds.length;
    final toPractise = counts.practiceCardIds.length;
    final reviewIsMain = counts.dueCount > 0;
    final started = deck > 0 || reviewIsMain;
    final waits = newAndReviewWait;
    final takesPremium = !waits && counts.newBlocked == CourseNewBlocked.premium; // New then opens Premium

    final reviewOn = idle && !waits && (refreshing || counts.dueCount > 0);
    final learnOn = idle && !waits && (refreshing || counts.canLearn || takesPremium);
    final practiceOn = idle && (refreshing || toPractise > 0);
    VoidCallback? run(CourseLessonKind kind, bool on) => on ? () => start!(kind) : null;

    final learnTitle = switch (counts.newBlocked) {
      _ when counts.canLearn => l10n.learnHubLearnNewTitle(counts.newCardIds.length),
      _ when waits => l10n.learnStartNewCards,
      CourseNewBlocked.comingSoon => l10n.courseLessonNewComingSoon,
      CourseNewBlocked.allInDeck => l10n.courseLessonNewAllInDeck,
      CourseNewBlocked.premium => l10n.premiumUnlock(counts.premiumLevel!),
      CourseNewBlocked.filtered => l10n.rulesFilterNoMatch,
      null => l10n.learnHubStartLearn,
    };
    final reviewSubtitle = waits
        ? l10n.needsConnection
        : counts.dueCount > 0
        ? '${l10n.learnHubReviewDueToday} · '
            '${l10n.learnHubReviewAboutMinutes(LearnHubSessionCards.estimateMinutes(counts.dueCount))}'
        : l10n.learnHubNothingDue;
    final here = w.hereIndex >= 0 ? courseStopLabel(w.items[w.hereIndex], l10n) : null;

    final (label, key, on, kind) = reviewIsMain
        ? (l10n.learnHubReviewTitle(counts.dueCount), reviewKey, reviewOn, CourseLessonKind.review)
        : (learnTitle, learnKey, learnOn, CourseLessonKind.learn);
    final other = reviewIsMain
        ? LearnHubTodayAction(
            cellKey: learnCellKey,
            icon: takesPremium ? Icons.workspace_premium : Icons.view_carousel_rounded,
            tint: LearnHubActionButton.learnTint,
            title: counts.canLearn || takesPremium ? learnTitle : l10n.learnStartNewCards,
            subtitle: waits
                ? l10n.needsConnection
                : counts.canLearn || takesPremium
                    ? (here ?? learnTitle)
                    : learnTitle,
            isStarting: starting == CourseLessonKind.learn,
            countsRefreshing: refreshing,
            onPressed: run(CourseLessonKind.learn, learnOn),
          )
        : LearnHubTodayAction(
            cellKey: reviewCellKey,
            icon: Icons.replay_rounded,
            tint: LearnHubActionButton.reviewTint,
            title: l10n.learnHubReviewTitle(counts.dueCount),
            subtitle: reviewSubtitle,
            isStarting: starting == CourseLessonKind.review,
            countsRefreshing: refreshing,
            onPressed: run(CourseLessonKind.review, reviewOn),
          );
    final practice = LearnHubTodayAction(
      cellKey: practiceCellKey,
      icon: Icons.shuffle_rounded,
      tint: LearnHubActionButton.practiceTint,
      title: l10n.learnStartPracticeLearnedCards,
      subtitle: toPractise > 0 ? l10n.courseLessonPracticeDeck(toPractise) : l10n.courseLessonPracticeEmpty,
      isStarting: starting == CourseLessonKind.practice,
      countsRefreshing: refreshing,
      onPressed: run(CourseLessonKind.practice, practiceOn),
    );

    return LearnHubPathStrip(
      key: const ValueKey<String>(stripKey),
      label: l10n.courseStripStop(window.cefr, w.position, w.total),
      labels: [for (final stop in w.items) courseStopLabel(stop, l10n)],
      hereIndex: w.hereIndex,
      stopHeight: _hereSize,
      onTap: onTap,
      action: CourseHubCtaButton(
        buttonKey: ValueKey<String>(key),
        label: waits ? '$label · ${l10n.needsConnection}' : label,
        accent: courseHubAccent(LearnHubActionButton.learnTint, enabled: on || starting == kind, scheme: scheme),
        enabled: on,
        isStarting: starting == kind,
        onPressed: run(kind, on),
        expanded: true,
      ),
      footer: started ? LearnHubTodayActions(actions: [other, practice]) : null,
      stops: [
        for (final (i, stop) in w.items.indexed)
          CourseGooseStopToken(
            key: ValueKey<String>(stopKey(stop.key)),
            stop: stop,
            isHere: i == w.hereIndex,
            locked: isLocked(stop),
            size: i == w.hereIndex ? _hereSize : _stopSize,
          ),
      ],
    );
  }
}
