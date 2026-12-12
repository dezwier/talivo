import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseHubActions extends StatelessWidget {
  const CourseHubActions({
    super.key,
    required this.articleCount,
    required this.onPractice,
    this.onFilter,
    this.isPracticeStarting = false,
    this.filterActive = false,
  });

  final int articleCount;
  final VoidCallback? onPractice;
  final VoidCallback? onFilter;
  final bool isPracticeStarting;
  final bool filterActive;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const tint = LearnHubActionButton.practiceTint;
    final enabled = onPractice != null && !isPracticeStarting;
    final accent = courseHubAccent(tint, enabled: enabled, scheme: scheme);
    final titleColor =
        enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.45);

    return CourseHubLandscapeCard(
      tint: tint,
      enabled: enabled,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _PracticeIconBadge(accent: accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.coursePracticeWhatYouKnow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.coursePracticeReadyCount(articleCount),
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
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: CourseHubCtaButton(
                  buttonKey: const ValueKey<String>('course-practice'),
                  label: l10n.coursePracticeStart,
                  accent: accent,
                  enabled: enabled,
                  isStarting: isPracticeStarting,
                  onPressed: isPracticeStarting ? null : onPractice,
                  expanded: true,
                  compact: true,
                ),
              ),
              const SizedBox(width: 10),
              _PracticeFilterButton(
                accent: accent,
                enabled: onFilter != null,
                active: filterActive,
                tooltip: l10n.coursePracticeFilterTooltip,
                onPressed: onFilter,
              ),
            ],
          ),
        ],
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
      width: 44,
      height: 44,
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
      child: const Icon(Icons.shuffle_rounded, size: 22, color: Colors.white),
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
            width: CourseHubCtaButton.compactHeight,
            height: CourseHubCtaButton.compactHeight,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(Icons.tune_rounded, size: 20, color: iconColor),
                if (active)
                  Positioned(
                    top: 8,
                    right: 8,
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
