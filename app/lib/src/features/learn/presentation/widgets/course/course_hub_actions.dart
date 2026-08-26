import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseHubActions extends StatelessWidget {
  const CourseHubActions({
    super.key,
    required this.onPractice,
    this.isPracticeStarting = false,
  });

  static const cardHeight = 114.0;
  static const widthFactor = 0.56;

  /// Height of the floating practice card.
  static const contentHeight = cardHeight;

  final VoidCallback? onPractice;
  final bool isPracticeStarting;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SizedBox(
      width: MediaQuery.sizeOf(context).width * widthFactor,
      child: _CoursePracticeCard(
        title: l10n.coursePracticeSmallPrint,
        eyebrow: l10n.learnStartPracticeLearnedCards,
        onPressed: isPracticeStarting ? null : onPractice,
        isStarting: isPracticeStarting,
      ),
    );
  }
}

class _CoursePracticeCard extends StatelessWidget {
  const _CoursePracticeCard({
    required this.eyebrow,
    required this.title,
    required this.onPressed,
    required this.isStarting,
  });

  final String eyebrow;
  final String title;
  final VoidCallback? onPressed;
  final bool isStarting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEnabled = onPressed != null && !isStarting;
    final tint = LearnHubActionButton.practiceTint;
    final fill = isEnabled
        ? LearnHubTileChrome.fill(tint)
        : theme.colorScheme.surfaceContainerHighest;
    final border = isEnabled
        ? LearnHubTileChrome.border(tint)
        : theme.colorScheme.outline.withValues(alpha: 0.28);
    final accent = isEnabled
        ? LearnHubTileChrome.accent(tint)
        : theme.colorScheme.onSurface.withValues(alpha: 0.38);
    final titleColor = isEnabled
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurface.withValues(alpha: 0.45);

    return LearnHubTileChrome.wrap(
      fill: fill,
      border: border,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(LearnHubTileChrome.radius - 1),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey<String>('course-practice'),
          onTap: isStarting ? null : onPressed,
          child: SizedBox(
            height: CourseHubActions.cardHeight - 2,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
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
                  : Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.fitness_center_rounded,
                            size: 20,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                eyebrow.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: AppTypography.scaleFontSize(10),
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  height: 1.1,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  height: 1.2,
                                  color: titleColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            size: 22,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
