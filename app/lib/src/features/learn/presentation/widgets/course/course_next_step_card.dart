import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

int courseLessonEstimateMinutes(CourseNextPathAction action) {
  if (action.isPractice) return 8;
  final lemmas = action.feature?.lemmaCount ?? 0;
  if (lemmas <= 0) return 6;
  return math.max(4, math.min(12, (lemmas / 8).round()));
}

class CourseNextStepCard extends StatelessWidget {
  const CourseNextStepCard({
    super.key,
    required this.action,
    required this.onContinue,
    this.isStarting = false,
  });

  final CourseNextPathAction action;
  final VoidCallback? onContinue;
  final bool isStarting;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const tint = LearnHubActionButton.learnTint;
    final enabled = onContinue != null && !isStarting && !action.isComplete;
    final accent = courseHubAccent(tint, enabled: enabled, scheme: scheme);
    final titleColor = enabled || action.isComplete
        ? scheme.onSurface
        : scheme.onSurface.withValues(alpha: 0.45);
    final title = action.isComplete
        ? l10n.courseCompleteTitle
        : action.isPractice
            ? l10n.courseCategoryPractice
            : (action.feature?.displayTitle ?? l10n.courseNextLesson);
    final badge = action.isPractice && !action.isComplete
        ? l10n.coursePracticeBadge(action.cefr)
        : l10n.courseLessonBadge(action.cefr, action.lessonNumber);
    final progress = action.progress.clamp(0.0, 1.0);
    final percent = (progress * 100).round();

    return CourseHubLandscapeCard(
      tint: tint,
      cefr: action.cefr,
      enabled: enabled || action.isComplete,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 7,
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
                        badge,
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
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                        color: titleColor,
                      ),
                    ),
                    if (!action.isComplete) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 15,
                            color: titleColor.withValues(alpha: 0.55),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l10n.courseLessonMinutes(
                              courseLessonEstimateMinutes(action),
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: titleColor.withValues(alpha: 0.55),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: 8),
                      Text(
                        l10n.courseCompleteSubtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: titleColor.withValues(alpha: 0.55),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                flex: 3,
                child: Align(
                  alignment: Alignment.topRight,
                  child: _PuzzleBadge(
                    accent: accent,
                    enabled: enabled || action.isComplete,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.courseLevelProgressLabel(action.cefr),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: titleColor.withValues(alpha: 0.58),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '$percent%',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: titleColor.withValues(alpha: 0.58),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        backgroundColor: accent.withValues(alpha: 0.16),
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
            ],
          ),
          if (!action.isComplete) ...[
            const SizedBox(height: 16),
            CourseHubCtaButton(
              buttonKey: const ValueKey<String>('course-next-step-continue'),
              label: l10n.courseContinueLesson,
              accent: accent,
              enabled: enabled,
              isStarting: isStarting,
              onPressed: onContinue,
              expanded: true,
            ),
          ],
        ],
      ),
    );
  }
}

class _PuzzleBadge extends StatelessWidget {
  const _PuzzleBadge({required this.accent, required this.enabled});

  final Color accent;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: enabled ? 0.82 : 0.40),
        shape: BoxShape.circle,
      ),
      child: const Icon(
        Icons.extension_rounded,
        size: 26,
        color: Colors.white,
      ),
    );
  }
}
