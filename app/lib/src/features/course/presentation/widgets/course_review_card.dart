import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_hub_card_chrome.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Course hub's Review card: how many theory cards are due, and a button to go over them.
/// With nothing due it only says so, quietly.
class CourseReviewCard extends StatelessWidget {
  const CourseReviewCard({
    super.key,
    required this.dueCount,
    required this.onReview,
    this.cefr,
  });

  final int dueCount;
  final VoidCallback? onReview;

  /// The level on screen, for the landscape crop.
  final String? cefr;

  static const startKey = 'course-review-start';
  static const nothingDueKey = 'course-review-nothing-due';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final hasDue = dueCount > 0;
    const tint = kCourseGooseDoneGreenSoft;
    final accent = courseHubAccent(tint, enabled: hasDue, scheme: theme.colorScheme);
    return CourseHubLandscapeCard(
      tint: tint,
      cefr: cefr,
      enabled: hasDue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.courseReviewTitle,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            hasDue ? l10n.courseReviewDueCount(dueCount) : l10n.courseReviewNothingDue,
            key: hasDue ? null : const ValueKey<String>(nothingDueKey),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: AppTypography.scaleFontSize(14),
              color: theme.colorScheme.onSurface.withValues(alpha: hasDue ? 0.8 : 0.6),
            ),
          ),
          if (hasDue) ...[
            const SizedBox(height: 14),
            CourseHubCtaButton(
              buttonKey: const ValueKey<String>(startKey),
              label: l10n.courseReviewStart,
              accent: accent,
              enabled: onReview != null,
              isStarting: false,
              onPressed: onReview,
              expanded: true,
              compact: true,
            ),
          ],
        ],
      ),
    );
  }
}
