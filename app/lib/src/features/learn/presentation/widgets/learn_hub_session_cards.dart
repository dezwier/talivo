import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/common_widgets/lesson_counts_summary.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/hub_in_place_text.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Seeds of the Learn hub's avatar-style art ([AvatarStyleArt.choice]), calm motifs behind text:
/// the large session card's (a quarter disc and a moon) and the learning bins' (a sun over hills).
const kLearnHubArtSeed = 47;
const kLearnHubBinsArtSeed = 16;

/// Review / Learn / Practice session cards shown above the Leitner chart (and on the Course tab,
/// with its own counts and copy).
///
/// When cards are due, Review is the large card and Learn New sits in the
/// row below. When nothing is due, those two swap so Learn New is prominent
/// and Review is the smaller, disabled tile. Without [showLearn] (a hub whose
/// path card starts New) it is the row alone: Review and Practice.
class LearnHubSessionCards extends StatelessWidget {
  const LearnHubSessionCards({
    super.key,
    required this.dueCount,
    required this.newAvailableCount,
    required this.practiceEligibleCount,
    required this.masteredFraction,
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
    this.showLearn = true,
  });

  final int dueCount;
  final int newAvailableCount;
  final int practiceEligibleCount;
  final double masteredFraction;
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

  /// False: New is elsewhere (the Course's path card); Review and Practice share one row.
  final bool showLearn;

  static const reviewHeight = 188.0;
  static const rowMinHeight = 76.0;
  static const gap = 16.0;

  static int estimateMinutes(int cardCount) {
    if (cardCount <= 0) return 0;
    return math.max(1, (cardCount * 20 / 60).round());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isStarting = startingScenario != null;
    final lessonSize =
        newLessonSize ?? LessonScenarioRegistry.newCards.cardsToLearn;
    final newSessionCount = newAvailableCount <= 0
        ? lessonSize
        : math.min(lessonSize, newAvailableCount);
    final reviewIsPrimary = dueCount > 0;
    final reviewSubtitle = dueCount > 0
        ? '${l10n.learnHubReviewDueToday} · ${l10n.learnHubReviewAboutMinutes(estimateMinutes(dueCount))}'
        : (firstNextReviewAt != null
            ? LessonCountsSummary.formatFirstNextReview(firstNextReviewAt)
            : l10n.learnHubNothingDue);
    // A disabled New (the Course says why in its subtitle) has no count to promise.
    final learnTitle = this.learnSubtitle != null && newAvailableCount <= 0
        ? l10n.learnStartNewCards
        : l10n.learnHubLearnNewTitle(newSessionCount);
    final learnSubtitle = this.learnSubtitle ??
        l10n.learnHubLearnNewAvailable(newAvailableCount);
    final reviewCanStart =
        canStart && !isStarting && (countsRefreshing || dueCount > 0);
    final learnCanStart =
        canStart && !isStarting && (countsRefreshing || newAvailableCount > 0);

    final reviewPrimary = _PrimarySessionCopy(
      tutorialKey: reviewTutorialKey,
      badge: l10n.learnStartReviewDueCards,
      title: l10n.learnHubReviewTitle(dueCount),
      subtitle: reviewSubtitle,
      actionLabel: l10n.learnHubStartReview,
      actionKey: 'learn-hub-review-start',
      isStarting: startingScenario == LessonScenario.reviewCards,
      countsRefreshing: countsRefreshing,
      onPressed: reviewCanStart ? onReview : null,
    );
    final learnPrimary = _PrimarySessionCopy(
      tutorialKey: learnTutorialKey,
      badge: l10n.learnStartNewCards,
      title: learnTitle,
      subtitle: learnSubtitle,
      actionLabel: l10n.learnHubStartLearn,
      actionKey: 'learn-hub-learn-start',
      isStarting: startingScenario == LessonScenario.newCards,
      countsRefreshing: countsRefreshing,
      onPressed: learnCanStart ? onLearn : null,
    );
    final reviewMini = _MiniSessionCopy(
      tutorialKey: reviewTutorialKey,
      cardKey: 'learn-hub-review',
      icon: Icons.replay_rounded,
      tint: LearnHubActionButton.reviewTint,
      title: l10n.learnHubReviewTitle(dueCount),
      subtitle: reviewSubtitle,
      isStarting: startingScenario == LessonScenario.reviewCards,
      countsRefreshing: countsRefreshing,
      pulseCopy: true,
      onPressed: reviewCanStart ? onReview : null,
    );
    final learnMini = _MiniSessionCopy(
      tutorialKey: learnTutorialKey,
      cardKey: 'learn-hub-learn',
      icon: Icons.view_carousel_rounded,
      tint: LearnHubActionButton.learnTint,
      title: learnTitle,
      subtitle: learnSubtitle,
      isStarting: startingScenario == LessonScenario.newCards,
      countsRefreshing: countsRefreshing,
      pulseCopy: true,
      onPressed: learnCanStart ? onLearn : null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showLearn) ...[
          _PrimarySessionCard(
            copy: reviewIsPrimary ? reviewPrimary : learnPrimary,
            masteredFraction: masteredFraction,
          ),
          const SizedBox(height: gap),
        ],
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MiniSessionCard(
                  copy: reviewIsPrimary && showLearn ? learnMini : reviewMini,
                ),
              ),
              const SizedBox(width: gap),
              Expanded(
                child: _MiniSessionCard(
                  copy: _MiniSessionCopy(
                    tutorialKey: practiceTutorialKey,
                    cardKey: 'learn-hub-practice',
                    icon: Icons.shuffle_rounded,
                    tint: LearnHubActionButton.practiceTint,
                    title: l10n.learnStartPracticeLearnedCards,
                    subtitle:
                        practiceSubtitle ?? l10n.learnHubPracticeChooseAny,
                    isStarting:
                        startingScenario == LessonScenario.practiceCards,
                    countsRefreshing: countsRefreshing,
                    pulseCopy: false,
                    onPressed: canStart &&
                            !isStarting &&
                            (countsRefreshing || practiceEligibleCount > 0)
                        ? onPractice
                        : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PrimarySessionCopy {
  const _PrimarySessionCopy({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.actionKey,
    required this.isStarting,
    required this.countsRefreshing,
    required this.onPressed,
    this.tutorialKey,
  });

  final String badge;
  final String title;
  final String subtitle;
  final String actionLabel;
  final String actionKey;
  final bool isStarting;
  final bool countsRefreshing;
  final VoidCallback? onPressed;
  final Key? tutorialKey;
}

class _MiniSessionCopy {
  const _MiniSessionCopy({
    required this.cardKey,
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.isStarting,
    required this.countsRefreshing,
    required this.pulseCopy,
    required this.onPressed,
    this.tutorialKey,
  });

  final String cardKey;
  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final bool isStarting;
  final bool countsRefreshing;
  final bool pulseCopy;
  final VoidCallback? onPressed;
  final Key? tutorialKey;
}

class _PrimarySessionCard extends StatelessWidget {
  const _PrimarySessionCard({
    required this.copy,
    required this.masteredFraction,
  });

  final _PrimarySessionCopy copy;
  final double masteredFraction;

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
      child: CourseHubLandscapeCard(
        tint: tint,
        artSeed: kLearnHubArtSeed,
        enabled: enabled || copy.isStarting,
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
                        loading: copy.countsRefreshing,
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
                        loading: copy.countsRefreshing,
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
                  countsRefreshing: copy.countsRefreshing,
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

class _MiniSessionCard extends StatelessWidget {
  const _MiniSessionCard({required this.copy});

  final _MiniSessionCopy copy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = copy.onPressed != null && !copy.isStarting;
    final accent = (enabled || copy.isStarting)
        ? LearnHubTileChrome.accent(copy.tint)
        : scheme.onSurface.withValues(alpha: 0.38);
    final titleColor =
        enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.45);

    return RepaintBoundary(
      key: copy.tutorialKey,
      child: LearnHubTileChrome.wrap(
        fill: LearnHubTileChrome.wash(
          copy.tint,
          scheme.surface,
          enabled: enabled || copy.isStarting,
          disabledFill: scheme.surfaceContainerHighest,
        ),
        border: LearnHubTileChrome.edge(
          copy.tint,
          scheme,
          enabled: enabled || copy.isStarting,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey<String>(copy.cardKey),
            onTap: copy.isStarting ? null : copy.onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: LearnHubSessionCards.rowMinHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 24),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          LearnHubIconWell(
                            icon: copy.icon,
                            accent: accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: copy.isStarting
                                ? const HubInPlaceButtonLoader()
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      HubInPlaceText(
                                        loading: copy.countsRefreshing &&
                                            copy.pulseCopy,
                                        text: copy.title,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w500,
                                          height: 1.2,
                                          color: titleColor,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      HubInPlaceText(
                                        loading: copy.countsRefreshing &&
                                            copy.pulseCopy,
                                        text: copy.subtitle,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: titleColor.withValues(
                                            alpha: 0.58,
                                          ),
                                          fontWeight: FontWeight.w400,
                                          height: 1.25,
                                          fontSize:
                                              AppTypography.scaleFontSize(11),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                    ),
                    if (!copy.isStarting)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: LearnHubCardCaret(enabled: enabled),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
