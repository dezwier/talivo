import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const _coursePracticeBackgroundAsset = 'assets/images/learn_hub_background.png';

class CourseHubActions extends StatelessWidget {
  const CourseHubActions({
    super.key,
    required this.articleCount,
    required this.onPractice,
    this.onFilter,
    this.isPracticeStarting = false,
    this.filterActive = false,
  });

  static const cardHeight = 136.0;

  final int articleCount;
  final VoidCallback? onPractice;
  final VoidCallback? onFilter;
  final bool isPracticeStarting;
  final bool filterActive;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return _CoursePracticeCard(
      title: l10n.coursePracticeSmallPrint,
      subtitle: l10n.coursePracticeArticleCount(articleCount),
      actionLabel: l10n.coursePracticeStart,
      onPressed: isPracticeStarting ? null : onPractice,
      onFilter: onFilter,
      isStarting: isPracticeStarting,
      filterActive: filterActive,
    );
  }
}

class _CoursePracticeCard extends StatelessWidget {
  const _CoursePracticeCard({
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onPressed,
    required this.isStarting,
    required this.filterActive,
    this.onFilter,
  });

  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback? onPressed;
  final VoidCallback? onFilter;
  final bool isStarting;
  final bool filterActive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = LearnHubActionButton.practiceTint;
    final enabled = onPressed != null && !isStarting;
    final accent = enabled
        ? LearnHubTileChrome.accent(tint)
        : scheme.onSurface.withValues(alpha: 0.38);
    final titleColor =
        enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.45);
    const radius = 18.0;

    return DecoratedBox(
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
          height: CourseHubActions.cardHeight,
          child: Stack(
            children: [
              Positioned.fill(
                child: Opacity(
                  opacity: enabled ? 0.34 : 0.16,
                  child: Image.asset(
                    _coursePracticeBackgroundAsset,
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
                    _PracticeIconBadge(accent: accent),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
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
                          _StartPracticeButton(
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
                    _PracticeFilterButton(
                      accent: accent,
                      enabled: onFilter != null,
                      active: filterActive,
                      tooltip: AppLocalizations.of(context)!
                          .coursePracticeFilterTooltip,
                      onPressed: onFilter,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PracticeIconBadge extends StatelessWidget {
  const _PracticeIconBadge({required this.accent});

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
        Icons.fitness_center_rounded,
        size: 24,
        color: accent,
      ),
    );
  }
}

class _StartPracticeButton extends StatelessWidget {
  const _StartPracticeButton({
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
        key: const ValueKey<String>('course-practice'),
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

class _PracticeFilterButton extends StatelessWidget {
  const _PracticeFilterButton({
    required this.accent,
    required this.enabled,
    required this.active,
    required this.tooltip,
    this.onPressed,
  });

  final Color accent;
  final bool enabled;
  final bool active;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iconColor =
        enabled ? accent : scheme.onSurface.withValues(alpha: 0.28);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey<String>('course-practice-filter'),
          onTap: enabled ? onPressed : null,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(Icons.tune_rounded, size: 22, color: iconColor),
                if (active)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1),
                      ),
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
