import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_greeting.dart';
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
    this.now,
    this.languageNameOverride,
    this.languageCodeOverride,
  });

  final int articleCount;
  final VoidCallback? onPractice;
  final VoidCallback? onFilter;
  final bool isPracticeStarting;
  final bool filterActive;
  final DateTime? now;
  final String? languageNameOverride;
  final String? languageCodeOverride;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = LearnHubActionButton.practiceTint;
    final enabled = onPractice != null && !isPracticeStarting;
    final accent = enabled
        ? LearnHubTileChrome.accent(tint)
        : scheme.onSurface.withValues(alpha: 0.38);
    const radius = 18.0;

    final border = Border.all(
      color: scheme.outline.withValues(alpha: enabled ? 0.14 : 0.10),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: scheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: border,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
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
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CourseGreeting(
                      now: now,
                      languageNameOverride: languageNameOverride,
                      languageCodeOverride: languageCodeOverride,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _StartPracticeButton(
                          label: l10n.coursePracticeStart,
                          accent: accent,
                          enabled: enabled,
                          isStarting: isPracticeStarting,
                          onPressed: isPracticeStarting ? null : onPractice,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.coursePracticeArticleCount(articleCount),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurface.withValues(alpha: 0.55),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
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
              ),
            ],
          ),
        ),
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
            width: 40,
            height: 40,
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
