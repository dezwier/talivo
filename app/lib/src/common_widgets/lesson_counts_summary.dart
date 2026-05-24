import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Compact row list: New, Learning, Graduated, Due, Total — used on Learn and in filter sheet.
class LessonCountsSummary extends StatelessWidget {
  final int conceptsWithBothLanguagesCount;
  final int dueCardsCount;
  final LeitnerDistribution? leitnerDistribution;

  const LessonCountsSummary({
    super.key,
    required this.conceptsWithBothLanguagesCount,
    required this.dueCardsCount,
    this.leitnerDistribution,
  });

  static int newCount(LeitnerDistribution? distribution) {
    if (distribution == null) return 0;
    return distribution.newConceptsCount;
  }

  static int _graduationBin(LeitnerDistribution? distribution) =>
      distribution?.graduationBin ?? 8;

  /// All learned cards below graduation threshold (includes due and not-due).
  static int learningCount(LeitnerDistribution? distribution) {
    if (distribution == null) return 0;
    final graduationBin = _graduationBin(distribution);
    return distribution.distribution
        .where((d) => d.bin >= 1 && d.bin < graduationBin)
        .fold<int>(0, (sum, d) => sum + d.count);
  }

  /// Learned cards below graduation threshold that are not due.
  static int practiceEligibleCount(LeitnerDistribution? distribution) {
    if (distribution == null) return 0;
    final graduationBin = _graduationBin(distribution);
    return distribution.distribution
        .where((d) => d.bin >= 1 && d.bin < graduationBin)
        .fold<int>(0, (sum, d) => sum + _effectiveNotDueCount(d));
  }

  static int _effectiveNotDueCount(LeitnerBinData binData) {
    if (binData.countNotDue == 0 &&
        binData.countDue == 0 &&
        binData.count > 0) {
      return binData.count;
    }
    return binData.countNotDue;
  }

  static int graduatedCount(LeitnerDistribution? distribution) {
    if (distribution == null) return 0;
    final graduationBin = _graduationBin(distribution);
    return distribution.distribution
        .where((d) => d.bin >= graduationBin)
        .fold<int>(0, (sum, d) => sum + d.count);
  }

  static int dueCount(LeitnerDistribution? distribution) {
    if (distribution == null) return 0;
    return distribution.distribution
        .where((d) => d.bin >= 1)
        .fold<int>(0, (sum, d) => sum + d.countDue);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final newCount = LessonCountsSummary.newCount(leitnerDistribution);
    final learningCount = LessonCountsSummary.learningCount(leitnerDistribution);
    final graduatedCount = LessonCountsSummary.graduatedCount(leitnerDistribution);
    final effectiveDueCardsCount =
        LessonCountsSummary.dueCount(leitnerDistribution);
    final scriptLevelTotal = newCount + learningCount + graduatedCount;
    final totalCount =
        scriptLevelTotal > 0 ? scriptLevelTotal : conceptsWithBothLanguagesCount;

    const rowColors = [
      Color(0xFF6B8E5A),
      Color.fromARGB(255, 95, 172, 202),
      Color.fromARGB(255, 243, 191, 19),
      Color.fromARGB(255, 222, 222, 222),
      null,
    ];
    final l10n = AppLocalizations.of(context)!;
    final cardsSuffix = l10n.leaderboardCountLabelCards;
    final firstNextReviewAt = leitnerDistribution?.firstNextReviewAt;
    final showDueTimeOnCounter = effectiveDueCardsCount == 0 &&
        firstNextReviewAt != null &&
        firstNextReviewAt.isAfter(DateTime.now());
    final dueLabel = showDueTimeOnCounter
        ? '${l10n.learnDueForReview} $cardsSuffix (${LessonCountsSummary.formatFirstNextReview(firstNextReviewAt)})'
        : '${l10n.learnDueForReview} $cardsSuffix';
    final labels = [
      '${l10n.learnNewCards} $cardsSuffix',
      '${l10n.learnLearningCards} $cardsSuffix',
      '${l10n.learnGraduatedCards} $cardsSuffix',
      dueLabel,
      '${l10n.learnTotalLabel} $cardsSuffix',
    ];

    final counts = [
      newCount,
      learningCount,
      graduatedCount,
      effectiveDueCardsCount,
      totalCount,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < labels.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i < labels.length - 1 ? 8.0 : 0),
            child: _TextRow(
              label: labels[i],
              count: counts[i],
              rowColor: rowColors[i],
              colorScheme: colorScheme,
              theme: theme,
            ),
          ),
      ],
    );
  }

  static String formatFirstNextReview(DateTime? date) {
    if (date == null) return 'in 1m';
    final now = DateTime.now();
    final difference = date.difference(now);
    if (difference.isNegative) return 'in 1m';
    if (difference.inMinutes == 0) return 'in 1m';
    if (difference.inDays == 0) {
      if (difference.inHours == 0) {
        return 'in ${difference.inMinutes}m';
      }
      final hours = difference.inHours;
      final minutes = difference.inMinutes.remainder(60);
      if (minutes == 0) return 'in ${hours}h';
      return 'in ${hours}h ${minutes}m';
    } else if (difference.inDays == 1) {
      return 'Tomorrow';
    } else if (difference.inDays < 7) {
      return 'in ${difference.inDays}d';
    } else if (difference.inDays < 28) {
      final weeks = (difference.inDays / 7).floor();
      return weeks == 1 ? 'in 1 week' : 'in $weeks weeks';
    } else if (difference.inDays < 365) {
      final months = (difference.inDays / 28).floor();
      return months == 1 ? 'in 1 month' : 'in $months months';
    } else {
      final years = (difference.inDays / 365).floor();
      return years == 1 ? 'in 1 year' : 'in $years years';
    }
  }
}

class _TextRow extends StatelessWidget {
  final String label;
  final int count;
  final Color? rowColor;
  final ColorScheme colorScheme;
  final ThemeData theme;

  const _TextRow({
    required this.label,
    required this.count,
    required this.rowColor,
    required this.colorScheme,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (rowColor != null) ...[
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: rowColor,
                    borderRadius: BorderRadius.circular(2),
                    border: Border.all(
                      color: rowColor!.withValues(alpha: 0.8),
                      width: 0.5,
                    ),
                  ),
                ),
              ],
              Flexible(
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w500,
                    fontSize: AppTypography.scaleFontSize(13.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        Text(
          count.toString(),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurface.withValues(alpha: 0.92),
            fontWeight: FontWeight.w500,
            fontSize: AppTypography.scaleFontSize(13.5),
          ),
          textAlign: TextAlign.right,
        ),
      ],
    );
  }
}
