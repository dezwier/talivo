import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cefr_in_place_popover.dart';
import 'package:archipelago/src/constants/cefr_colors.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/text_utils.dart';

/// Shown on the overall CEFR badge while the user is still below A1.
const String kCefrNoLevelLabel = 'Pre-A1';

/// Icon of the screen a track is earned on (Cards, Course, Talks).
IconData cefrTrackIcon(CefrTrackKind kind) {
  switch (kind) {
    case CefrTrackKind.vocabulary:
      return Icons.view_carousel_rounded;
    case CefrTrackKind.theory:
      return Icons.route_rounded;
    case CefrTrackKind.communication:
      return Icons.forum_outlined;
  }
}

String cefrTrackTitle(AppLocalizations l10n, CefrTrackKind kind) {
  switch (kind) {
    case CefrTrackKind.vocabulary:
      return l10n.cefrTrackVocabularyTitle;
    case CefrTrackKind.theory:
      return l10n.cefrTrackTheoryTitle;
    case CefrTrackKind.communication:
      return l10n.cefrTrackCommunicationTitle;
  }
}

String cefrTrackXpLabel(AppLocalizations l10n, CefrTrackProgress track) {
  final xp = formatCountWithDotSeparator(track.xp);
  if (track.xpToNext <= 0) {
    return l10n.cefrTrackXpComplete(xp);
  }
  return l10n.cefrTrackXpTowardNext(
    xp,
    formatCountWithDotSeparator(track.xpToNext),
  );
}

String cefrTrackLevelLabel(AppLocalizations l10n, CefrTrackProgress track) {
  return l10n.cefrTrackLevel(track.level);
}

String cefrMilestoneHeading(AppLocalizations l10n, OverallCefrProgress cefr) {
  final next = cefr.nextLevel;
  if (cefr.level == null) return l10n.cefrReachA1Hint;
  if (next == null) return l10n.cefrMilestoneC2Heading;
  return l10n.cefrMilestoneNextHeading(next);
}

String cefrXpSourceLabel(AppLocalizations l10n, CefrXpSource source) {
  final count = formatCountWithDotSeparator(source.count);
  final xp = formatCountWithDotSeparator(source.xp);
  switch (source.kind) {
    case 'learn_word_card':
      return l10n.cefrXpSourceLearnWord(count, xp);
    case 'word_bin_advance':
      return l10n.cefrXpSourceWordBin(count, xp);
    case 'graduate_word':
      return l10n.cefrXpSourceGraduateWord(count, xp);
    case 'learn_sentence_card':
      return l10n.cefrXpSourceLearnSentence(count, xp);
    case 'sentence_bin_advance':
      return l10n.cefrXpSourceSentenceBin(count, xp);
    case 'graduate_sentence':
      return l10n.cefrXpSourceGraduateSentence(count, xp);
    case 'complete_lesson':
      return l10n.cefrXpSourceLesson(count, xp);
    case 'standalone_exercise_success':
      return l10n.cefrXpSourceExercise(count, xp);
    case 'word_sent':
      return l10n.cefrXpSourceTalksWord(count, xp);
    default:
      return '${source.kind}: $count · $xp XP';
  }
}

List<CefrPopoverLine> cefrXpSourceLines(
  AppLocalizations l10n,
  CefrTrackProgress track,
) {
  if (track.sources.isEmpty) {
    return [CefrPopoverLine(label: l10n.cefrXpSourceNone)];
  }
  return [
    for (final source in track.sources)
      CefrPopoverLine(
        done: source.xp > 0,
        label: cefrXpSourceLabel(l10n, source),
      ),
  ];
}

List<CefrPopoverLine> cefrMilestoneLines(
  AppLocalizations l10n,
  OverallCefrProgress cefr,
) {
  return [
    for (final milestone in cefr.milestones)
      CefrPopoverLine(
        done: milestone.complete,
        label: cefrMilestoneLabel(l10n, milestone),
      ),
  ];
}

String cefrMilestoneLabel(AppLocalizations l10n, CefrMilestone milestone) {
  final current = formatCountWithDotSeparator(milestone.current);
  final target = formatCountWithDotSeparator(milestone.target);
  switch (milestone.kind) {
    case 'cards':
      return l10n.cefrMilestoneCards(current, target);
    case 'lessons':
      return l10n.cefrMilestoneLessons(current, target);
    case 'exercises':
      return l10n.cefrMilestoneExercises(current, target);
    case 'talks':
      return l10n.cefrMilestoneTalks(current, target);
    default:
      return '${milestone.kind}: $current / $target';
  }
}

/// Pastel CEFR colours for the overall language badge.
class CefrLevelColors {
  const CefrLevelColors({
    required this.badgeBackground,
    required this.badgeForeground,
  });

  final Color badgeBackground;
  final Color badgeForeground;

  factory CefrLevelColors.of(String? level, ColorScheme colorScheme) {
    if (level == null) {
      return CefrLevelColors(
        badgeBackground: colorScheme.surfaceContainerHighest,
        badgeForeground: colorScheme.onSurface.withValues(alpha: 0.6),
      );
    }
    final background = cefrPastelBg(level, colorScheme);
    return CefrLevelColors(
      badgeBackground: background,
      badgeForeground: onCefrPastelBg(background, colorScheme),
    );
  }
}

class CefrCardChrome extends StatelessWidget {
  const CefrCardChrome({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.clipBehavior = Clip.none,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final decoration = BoxDecoration(
      color: colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: colorScheme.outline.withValues(alpha: 0.2),
        width: 1,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
    );
    if (clipBehavior == Clip.none) {
      return Container(
        decoration: decoration,
        padding: padding,
        child: child,
      );
    }
    return Container(
      decoration: decoration,
      clipBehavior: clipBehavior,
      child: Padding(padding: padding, child: child),
    );
  }
}

class CefrLevelBadge extends StatelessWidget {
  const CefrLevelBadge({
    super.key,
    required this.level,
  });

  final String? level;

  @override
  Widget build(BuildContext context) {
    final colors = CefrLevelColors.of(level, Theme.of(context).colorScheme);
    return _LevelBadge(
      label: level ?? kCefrNoLevelLabel,
      background: colors.badgeBackground,
      foreground: colors.badgeForeground,
      size: _LevelBadgeSize.large,
    );
  }
}

/// Compact numeric level chip. Tap to see progress to the next level and
/// how that XP was earned.
class CefrSkillLevelBadge extends StatelessWidget {
  const CefrSkillLevelBadge({
    super.key,
    required this.track,
    this.isLoading = false,
    this.onDark = false,
    this.interactive = true,
  });

  final CefrTrackProgress track;
  final bool isLoading;
  final bool onDark;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final label = isLoading ? '—' : cefrTrackLevelLabel(l10n, track);
    final Color background;
    final Color foreground;
    Color? border;
    if (isLoading) {
      background = onDark
          ? Colors.white.withValues(alpha: 0.16)
          : colorScheme.surfaceContainerHighest;
      foreground =
          onDark ? Colors.white : colorScheme.onSurface.withValues(alpha: 0.6);
      border = onDark ? Colors.white.withValues(alpha: 0.28) : null;
    } else {
      background = skillLevelPastelBg(track.level, colorScheme);
      foreground = onCefrPastelBg(background, colorScheme);
    }
    final chip = _LevelBadge(
      label: label,
      background: background,
      foreground: foreground,
      border: border,
      size: onDark ? _LevelBadgeSize.compact : _LevelBadgeSize.regular,
    );
    if (!interactive) return chip;
    return CefrInPlacePopover(
      enabled: !isLoading,
      semanticLabel: isLoading
          ? label
          : '${cefrTrackTitle(l10n, track.kind)}: '
              '${cefrTrackLevelLabel(l10n, track)}. '
              '${cefrTrackXpLabel(l10n, track)}',
      builder: (ctx) => CefrTrackPopover(track: track),
      child: chip,
    );
  }
}

/// One skill on the profile: icon, name, and tappable level badge.
class CefrSkillTrackTile extends StatelessWidget {
  const CefrSkillTrackTile({
    super.key,
    required this.track,
    this.isLoading = false,
  });

  final CefrTrackProgress track;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final label = isLoading ? '—' : cefrTrackLevelLabel(l10n, track);
    return CefrInPlacePopover(
      enabled: !isLoading,
      semanticLabel: isLoading
          ? '${cefrTrackTitle(l10n, track.kind)}: $label'
          : '${cefrTrackTitle(l10n, track.kind)}: '
              '${cefrTrackLevelLabel(l10n, track)}. '
              '${cefrTrackXpLabel(l10n, track)}',
      builder: (ctx) => CefrTrackPopover(track: track),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.onSurface.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                cefrTrackIcon(track.kind),
                size: 22,
                color: colorScheme.primary,
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    cefrTrackTitle(l10n, track.kind),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              CefrSkillLevelBadge(
                track: track,
                isLoading: isLoading,
                interactive: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Progress to the next level, XP counts, then the existing XP-source list.
class CefrTrackPopover extends StatelessWidget {
  const CefrTrackPopover({super.key, required this.track});

  final CefrTrackProgress track;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final onPanel = colorScheme.onInverseSurface;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          cefrTrackLevelLabel(l10n, track),
          style: theme.textTheme.labelLarge?.copyWith(
            color: onPanel,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            minHeight: 6,
            value: track.progress,
            backgroundColor: onPanel.withValues(alpha: 0.18),
            valueColor: AlwaysStoppedAnimation<Color>(colorScheme.tertiary),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          cefrTrackXpLabel(l10n, track),
          style: theme.textTheme.labelSmall?.copyWith(
            color: onPanel.withValues(alpha: 0.82),
          ),
        ),
        const SizedBox(height: 12),
        Divider(height: 1, color: onPanel.withValues(alpha: 0.18)),
        const SizedBox(height: 10),
        CefrPopoverList(
          heading: l10n.cefrXpSourceHeading,
          lines: cefrXpSourceLines(l10n, track),
        ),
      ],
    );
  }
}

enum _LevelBadgeSize { compact, regular, large }

class _LevelBadge extends StatelessWidget {
  const _LevelBadge({
    required this.label,
    required this.background,
    required this.foreground,
    this.border,
    this.size = _LevelBadgeSize.regular,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color? border;
  final _LevelBadgeSize size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLarge = size == _LevelBadgeSize.large;
    final isCompact = size == _LevelBadgeSize.compact;
    final textStyle = (isLarge
            ? theme.textTheme.titleMedium
            : isCompact
                ? theme.textTheme.labelSmall
                : theme.textTheme.labelMedium)
        ?.copyWith(
      color: foreground,
      fontWeight: FontWeight.w800,
      height: 1.1,
      letterSpacing: isLarge ? 0.4 : 0.15,
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isLarge
            ? 14
            : isCompact
                ? 8
                : 10,
        vertical: isLarge
            ? 7
            : isCompact
                ? 2
                : 4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(isLarge ? 10 : 8),
        border: border == null
            ? (isLarge
                ? Border.all(
                    color: Color.lerp(background, foreground, 0.22)!,
                    width: 1,
                  )
                : null)
            : Border.all(color: border!, width: 1),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.visible,
        style: textStyle,
      ),
    );
  }
}
