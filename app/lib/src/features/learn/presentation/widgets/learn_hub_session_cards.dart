import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/lesson_counts_summary.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const _learnHubBackgroundAsset = 'assets/images/learn_hub_background.png';

/// Review / Learn / Practice session cards shown above the Leitner chart.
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
    this.onReview,
    this.onLearn,
    this.onPractice,
    this.reviewTutorialKey,
    this.learnTutorialKey,
    this.practiceTutorialKey,
  });

  final int dueCount;
  final int newAvailableCount;
  final int practiceEligibleCount;
  final double masteredFraction;
  final DateTime? firstNextReviewAt;
  final bool canStart;
  final LessonScenario? startingScenario;
  final VoidCallback? onReview;
  final VoidCallback? onLearn;
  final VoidCallback? onPractice;
  final Key? reviewTutorialKey;
  final Key? learnTutorialKey;
  final Key? practiceTutorialKey;

  static const reviewHeight = 136.0;
  static const rowMinHeight = 76.0;
  static const gap = 10.0;

  static int estimateMinutes(int cardCount) {
    if (cardCount <= 0) return 0;
    return math.max(1, (cardCount * 20 / 60).round());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isStarting = startingScenario != null;
    final nextReview = firstNextReviewAt;
    final newSessionCount = newAvailableCount <= 0
        ? LessonScenarioRegistry.newCards.cardsToLearn
        : math.min(
            LessonScenarioRegistry.newCards.cardsToLearn,
            newAvailableCount,
          );
    final reviewSubtitle = dueCount > 0
        ? '${l10n.learnHubReviewDueToday} · ${l10n.learnHubReviewAboutMinutes(estimateMinutes(dueCount))}'
        : (nextReview != null && nextReview.isAfter(DateTime.now())
            ? LessonCountsSummary.formatFirstNextReview(nextReview)
            : l10n.learnHubNothingDue);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ReviewSessionCard(
          tutorialKey: reviewTutorialKey,
          title: l10n.learnHubReviewTitle(dueCount),
          subtitle: reviewSubtitle,
          actionLabel: l10n.learnHubStartReview,
          masteredFraction: masteredFraction,
          isStarting: startingScenario == LessonScenario.reviewCards,
          onPressed: canStart && dueCount > 0 && !isStarting ? onReview : null,
        ),
        const SizedBox(height: gap),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MiniSessionCard(
                  tutorialKey: learnTutorialKey,
                  icon: Icons.view_carousel_rounded,
                  tint: LearnHubActionButton.learnTint,
                  title: l10n.learnHubLearnNewTitle(newSessionCount),
                  subtitle: l10n.learnHubLearnNewAvailable(newAvailableCount),
                  isStarting: startingScenario == LessonScenario.newCards,
                  onPressed: canStart && newAvailableCount > 0 && !isStarting
                      ? onLearn
                      : null,
                ),
              ),
              const SizedBox(width: gap),
              Expanded(
                child: _MiniSessionCard(
                  tutorialKey: practiceTutorialKey,
                  icon: Icons.shuffle_rounded,
                  tint: LearnHubActionButton.practiceTint,
                  title: l10n.learnStartPracticeLearnedCards,
                  subtitle: l10n.learnHubPracticeChooseAny,
                  isStarting: startingScenario == LessonScenario.practiceCards,
                  onPressed:
                      canStart && practiceEligibleCount > 0 && !isStarting
                          ? onPractice
                          : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReviewSessionCard extends StatelessWidget {
  const _ReviewSessionCard({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.masteredFraction,
    required this.isStarting,
    required this.onPressed,
    this.tutorialKey,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final double masteredFraction;
  final bool isStarting;
  final VoidCallback? onPressed;
  final Key? tutorialKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = LearnHubActionButton.learnTint;
    final enabled = onPressed != null && !isStarting;
    final accent = enabled
        ? LearnHubTileChrome.accent(tint)
        : scheme.onSurface.withValues(alpha: 0.38);
    final titleColor =
        enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.45);
    const radius = 18.0;

    return RepaintBoundary(
      key: tutorialKey,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          color: scheme.surface,
          border: Border.all(
            color: scheme.outline.withValues(alpha: enabled ? 0.14 : 0.10),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            height: LearnHubSessionCards.reviewHeight,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Opacity(
                    opacity: enabled ? 0.34 : 0.16,
                    child: Image.asset(
                      _learnHubBackgroundAsset,
                      fit: BoxFit.cover,
                      alignment: const Alignment(0.0, -0.45),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _ReviewIconBadge(accent: accent),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w500,
                                height: 1.15,
                                color: titleColor,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: titleColor.withValues(alpha: 0.55),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _StartReviewButton(
                              label: actionLabel,
                              accent: accent,
                              enabled: enabled,
                              isStarting: isStarting,
                              onPressed: onPressed,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      _MasteredProgressRing(
                        fraction: masteredFraction,
                        accent: accent,
                        enabled: enabled,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReviewIconBadge extends StatelessWidget {
  const _ReviewIconBadge({required this.accent});

  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(
        Icons.layers_rounded,
        size: 24,
        color: accent,
      ),
    );
  }
}

class _StartReviewButton extends StatelessWidget {
  const _StartReviewButton({
    required this.label,
    required this.accent,
    required this.enabled,
    required this.isStarting,
    required this.onPressed,
  });

  final String label;
  final Color accent;
  final bool enabled;
  final bool isStarting;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled ? accent : accent.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: const ValueKey<String>('learn-hub-review-start'),
        onTap: isStarting ? null : onPressed,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: isStarting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: AppTypography.scaleFontSize(13),
                  ),
                ),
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
  });

  final double fraction;
  final Color accent;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final clamped = fraction.clamp(0.0, 1.0);
    final label = '${(clamped * 100).round()}%';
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
              track: accent.withValues(alpha: enabled ? 0.18 : 0.10),
              fill: accent,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: AppTypography.scaleFontSize(14),
              color: enabled
                  ? accent
                  : Theme.of(context).colorScheme.onSurface.withValues(
                        alpha: 0.45,
                      ),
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
  const _MiniSessionCard({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.isStarting,
    required this.onPressed,
    this.tutorialKey,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final bool isStarting;
  final VoidCallback? onPressed;
  final Key? tutorialKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = onPressed != null && !isStarting;
    final accent = enabled
        ? LearnHubTileChrome.accent(tint)
        : scheme.onSurface.withValues(alpha: 0.38);
    final titleColor =
        enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.45);

    return RepaintBoundary(
      key: tutorialKey,
      child: LearnHubTileChrome.wrap(
        fill: LearnHubTileChrome.wash(
          tint,
          scheme.surface,
          enabled: enabled,
          disabledFill: scheme.surfaceContainerHighest,
        ),
        border: LearnHubTileChrome.edge(tint, scheme, enabled: enabled),
        glow: enabled ? tint : null,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey<String>(
              tint == LearnHubActionButton.learnTint
                  ? 'learn-hub-learn'
                  : 'learn-hub-practice',
            ),
            onTap: isStarting ? null : onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: LearnHubSessionCards.rowMinHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 8, 8),
                child: isStarting
                    ? Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            valueColor: AlwaysStoppedAnimation<Color>(accent),
                          ),
                        ),
                      )
                    : Stack(
                        fit: StackFit.expand,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 24),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _SessionIconWell(
                                  icon: icon,
                                  accent: accent,
                                  size: 36,
                                  iconSize: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        title,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w500,
                                          height: 1.2,
                                          color: titleColor,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        subtitle,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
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
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: scheme.surface.withValues(alpha: 0.92),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color:
                                        Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: enabled
                                    ? scheme.onSurface.withValues(alpha: 0.55)
                                    : scheme.onSurface.withValues(alpha: 0.28),
                              ),
                            ),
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

class _SessionIconWell extends StatelessWidget {
  const _SessionIconWell({
    required this.icon,
    required this.accent,
    required this.size,
    required this.iconSize,
  });

  final IconData icon;
  final Color accent;
  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: accent,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.28),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(icon, size: iconSize, color: Colors.white),
    );
  }
}
