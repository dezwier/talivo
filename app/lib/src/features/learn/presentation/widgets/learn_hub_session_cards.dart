import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/common_widgets/lesson_counts_summary.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/hub_in_place_text.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_today_actions.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Seeds of the Learn hub's avatar-style art ([AvatarStyleArt.choice]), calm motifs behind text:
/// the large session card's (a quarter disc and a moon) and the learning bins' (a sun over hills).
const kLearnHubArtSeed = 47;
const kLearnHubBinsArtSeed = 16;

/// Today's lessons of a hub in one card ([CourseHubLandscapeCard]): the main lesson on top, with
/// the share of mastered cards, and the other two in a band at the bottom
/// ([LearnHubTodayActions]).
///
/// When cards are due, Review is the main lesson and Learn New sits in the band beside Practice.
/// When nothing is due, those two swap: Learn New is the main lesson and Review, off, says when the
/// next card is due. Until anything is learned ([started] false) there is nothing to review or
/// practise: the band is left out and the card is Learn New alone.
class LearnHubSessionCards extends StatelessWidget {
  const LearnHubSessionCards({
    super.key,
    required this.dueCount,
    required this.newAvailableCount,
    required this.practiceEligibleCount,
    required this.masteredFraction,
    required this.started,
    this.firstNextReviewAt,
    required this.canStart,
    this.startingScenario,
    this.countsRefreshing = false,
    this.onReview,
    this.onLearn,
    this.onPractice,
    this.reviewTutorialKey,
    this.learnTutorialKey,
    this.practiceTutorialKey,
    this.newLessonSize,
    this.learnSubtitle,
    this.practiceSubtitle,
    this.unlock,
    this.kept,
    this.isOnline = true,
    this.newWaits = false,
    this.reviewWaits = false,
  });

  /// How many cards are kept on the device for each lesson, when the counts could not be loaded:
  /// a lesson starts when it has any, whatever the counts say. Null when they were.
  final ({int review, int learn, int practice})? kept;

  /// Without a connection a lesson with nothing [kept] is off and says it needs one.
  final bool isOnline;

  /// After a language switch made without a connection, New or Review waits for the API: it is off
  /// and says it needs a connection, whatever is kept.
  final bool newWaits;
  final bool reviewWaits;

  /// In place of New once no new card is left: the free pack finished, and Premium for the next.
  final ({String title, String subtitle, String action, VoidCallback onPressed})? unlock;

  final int dueCount;
  final int newAvailableCount;
  final int practiceEligibleCount;
  final double masteredFraction;

  /// Anything learned yet: false for a new learner, who sees Learn New alone.
  final bool started;
  final DateTime? firstNextReviewAt;
  final bool canStart;
  final LessonScenario? startingScenario;
  final bool countsRefreshing;
  final VoidCallback? onReview;
  final VoidCallback? onLearn;
  final VoidCallback? onPractice;
  final Key? reviewTutorialKey;
  final Key? learnTutorialKey;
  final Key? practiceTutorialKey;

  /// How many new cards a lesson brings; null: the Learn tab's.
  final int? newLessonSize;

  /// In place of "{count} available" under Learn.
  final String? learnSubtitle;

  /// In place of "Choose any cards" under Practice.
  final String? practiceSubtitle;

  /// The card's height without its band, and with it, for the hub's loading skeleton.
  static const mainHeight = 174.0;
  static const height = mainHeight + LearnHubTodayActions.minHeight + 1;
  static const gap = 16.0;

  static int estimateMinutes(int cardCount) {
    if (cardCount <= 0) return 0;
    return math.max(1, (cardCount * 20 / 60).round());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isStarting = startingScenario != null;
    final kept = this.kept;
    // The counts may be older than what is kept, or missing.
    final dueCount = kept != null && this.dueCount <= 0 ? kept.review : this.dueCount;
    final newAvailableCount =
        kept != null && this.newAvailableCount <= 0 ? kept.learn : this.newAvailableCount;
    bool canStartWith(int count, int? keptCount) =>
        canStart &&
        !isStarting &&
        ((keptCount ?? 0) > 0 || isOnline && (countsRefreshing || count > 0));
    bool needsConnection(int? keptCount) => !isOnline && keptCount == 0;
    final lessonSize =
        newLessonSize ?? LessonScenarioRegistry.newCards.cardsToLearn;
    final newSessionCount = newAvailableCount <= 0
        ? lessonSize
        : math.min(lessonSize, newAvailableCount);
    final reviewIsPrimary = dueCount > 0;
    final reviewSubtitle = reviewWaits || needsConnection(kept?.review)
        ? l10n.needsConnection
        : dueCount > 0
        ? '${l10n.learnHubReviewDueToday} · ${l10n.learnHubReviewAboutMinutes(estimateMinutes(dueCount))}'
        : (firstNextReviewAt != null
            ? LessonCountsSummary.formatFirstNextReview(firstNextReviewAt)
            : l10n.learnHubNothingDue);
    // A disabled New (the Course says why in its subtitle) has no count to promise.
    final unlock =
        isOnline && !newWaits && newAvailableCount <= 0 && !countsRefreshing ? this.unlock : null;
    final learnTitle = unlock != null
        ? unlock.title
        : this.learnSubtitle != null && newAvailableCount <= 0
        ? l10n.learnStartNewCards
        : l10n.learnHubLearnNewTitle(newSessionCount);
    final learnSubtitle = newWaits || needsConnection(kept?.learn)
        ? l10n.needsConnection
        : unlock?.subtitle ?? this.learnSubtitle ??
            l10n.learnHubLearnNewAvailable(newAvailableCount);
    final reviewCanStart = !reviewWaits && canStartWith(dueCount, kept?.review);
    final learnCanStart = !newWaits && canStartWith(newAvailableCount, kept?.learn);

    final main = reviewIsPrimary
        ? _MainLessonCopy(
            tutorialKey: reviewTutorialKey,
            badge: l10n.learnStartReviewDueCards,
            title: l10n.learnHubReviewTitle(dueCount),
            subtitle: reviewSubtitle,
            actionLabel: l10n.learnHubStartReview,
            actionKey: 'learn-hub-review-start',
            isStarting: startingScenario == LessonScenario.reviewCards,
            onPressed: reviewCanStart ? onReview : null,
          )
        : _MainLessonCopy(
            tutorialKey: learnTutorialKey,
            badge: l10n.learnStartNewCards,
            title: learnTitle,
            subtitle: learnSubtitle,
            actionLabel: unlock?.action ?? l10n.learnHubStartLearn,
            actionKey: 'learn-hub-learn-start',
            isStarting: startingScenario == LessonScenario.newCards,
            onPressed: unlock?.onPressed ?? (learnCanStart ? onLearn : null),
          );
    final other = reviewIsPrimary
        ? LearnHubTodayAction(
            tutorialKey: learnTutorialKey,
            cellKey: 'learn-hub-learn',
            icon: unlock != null ? Icons.workspace_premium : Icons.view_carousel_rounded,
            tint: LearnHubActionButton.learnTint,
            title: learnTitle,
            subtitle: learnSubtitle,
            isStarting: startingScenario == LessonScenario.newCards,
            countsRefreshing: countsRefreshing,
            onPressed: unlock?.onPressed ?? (learnCanStart ? onLearn : null),
          )
        : LearnHubTodayAction(
            tutorialKey: reviewTutorialKey,
            cellKey: 'learn-hub-review',
            icon: Icons.replay_rounded,
            tint: LearnHubActionButton.reviewTint,
            // Nothing due by what is kept is no count to show.
            title: kept != null && dueCount <= 0
                ? l10n.learnStartReviewDueCards
                : l10n.learnHubReviewTitle(dueCount),
            subtitle: reviewSubtitle,
            isStarting: startingScenario == LessonScenario.reviewCards,
            countsRefreshing: countsRefreshing,
            onPressed: reviewCanStart ? onReview : null,
          );
    final practice = LearnHubTodayAction(
      tutorialKey: practiceTutorialKey,
      cellKey: 'learn-hub-practice',
      icon: Icons.shuffle_rounded,
      tint: LearnHubActionButton.practiceTint,
      title: l10n.learnStartPracticeLearnedCards,
      subtitle: needsConnection(kept?.practice)
          ? l10n.needsConnection
          : practiceSubtitle ?? l10n.learnHubPracticeChooseAny,
      isStarting: startingScenario == LessonScenario.practiceCards,
      onPressed: canStartWith(practiceEligibleCount, kept?.practice) ? onPractice : null,
    );
    // A learner who has started keeps the band, also while their counts reload.
    final showBand = started || reviewIsPrimary || (kept?.practice ?? 0) > 0;
    final mainEnabled = main.onPressed != null && !main.isStarting;

    return CourseHubLandscapeCard(
      tint: LearnHubActionButton.learnTint,
      artSeed: kLearnHubArtSeed,
      enabled: mainEnabled || main.isStarting,
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MainLesson(
            copy: main,
            masteredFraction: masteredFraction,
            countsRefreshing: countsRefreshing,
          ),
          if (showBand) LearnHubTodayActions(actions: [other, practice]),
        ],
      ),
    );
  }
}

class _MainLessonCopy {
  const _MainLessonCopy({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.actionKey,
    required this.isStarting,
    required this.onPressed,
    this.tutorialKey,
  });

  final String badge;
  final String title;
  final String subtitle;
  final String actionLabel;
  final String actionKey;
  final bool isStarting;
  final VoidCallback? onPressed;
  final Key? tutorialKey;
}

/// The top of the card: the main lesson's badge, title and subtitle beside the mastered ring, over
/// its button.
class _MainLesson extends StatelessWidget {
  const _MainLesson({
    required this.copy,
    required this.masteredFraction,
    required this.countsRefreshing,
  });

  final _MainLessonCopy copy;
  final double masteredFraction;
  final bool countsRefreshing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const tint = LearnHubActionButton.learnTint;
    final enabled = copy.onPressed != null && !copy.isStarting;
    final accent = courseHubAccent(tint, enabled: enabled, scheme: scheme);
    final titleColor =
        enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.45);

    return RepaintBoundary(
      key: copy.tutorialKey,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          copy.badge,
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w800,
                            fontSize: AppTypography.scaleFontSize(11),
                            letterSpacing: 0.4,
                            height: 1.1,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      HubInPlaceText(
                        loading: countsRefreshing,
                        text: copy.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      HubInPlaceText(
                        loading: countsRefreshing,
                        text: copy.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: titleColor.withValues(alpha: 0.55),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _MasteredProgressRing(
                  fraction: masteredFraction,
                  accent: accent,
                  enabled: enabled || copy.isStarting,
                  countsRefreshing: countsRefreshing,
                ),
              ],
            ),
            const SizedBox(height: 16),
            CourseHubCtaButton(
              buttonKey: ValueKey<String>(copy.actionKey),
              label: copy.actionLabel,
              accent: accent,
              enabled: enabled,
              isStarting: copy.isStarting,
              onPressed: copy.onPressed,
              expanded: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _MasteredProgressRing extends StatelessWidget {
  const _MasteredProgressRing({
    required this.fraction,
    required this.accent,
    required this.enabled,
    required this.countsRefreshing,
  });

  final double fraction;
  final Color accent;
  final bool enabled;
  final bool countsRefreshing;

  @override
  Widget build(BuildContext context) {
    final clamped = fraction.clamp(0.0, 1.0);
    final label = '${(clamped * 100).round()}%';
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    // The accent is darkened for white cards, which leaves the arc and the
    // percentage barely above the dark card. Lift both, and keep the empty
    // track neutral so it reads as unfilled rather than as a second green.
    final ring = isDark ? Color.lerp(accent, Colors.white, 0.45)! : accent;
    final track = isDark
        ? scheme.onSurface.withValues(alpha: enabled ? 0.22 : 0.12)
        : accent.withValues(alpha: enabled ? 0.18 : 0.10);
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(72, 72),
            painter: _RingPainter(
              fraction: clamped,
              track: track,
              fill: ring,
            ),
          ),
          HubInPlaceText(
            loading: countsRefreshing,
            text: label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: AppTypography.scaleFontSize(14),
              color: enabled ? ring : scheme.onSurface.withValues(alpha: 0.45),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.fraction,
    required this.track,
    required this.fill,
  });

  final double fraction;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide / 2) - 5;
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    final fillPaint = Paint()
      ..color = fill
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, trackPaint);
    if (fraction > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * fraction,
        false,
        fillPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.track != track ||
        oldDelegate.fill != fill;
  }
}
