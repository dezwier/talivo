import 'package:flutter/material.dart';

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

/// One skill: name, numeric level, XP bar, current and remaining XP.
class CefrProgressTrackContent extends StatelessWidget {
  const CefrProgressTrackContent({
    super.key,
    required this.track,
    this.isLoading = false,
    this.compact = false,
  });

  final CefrTrackProgress track;
  final bool isLoading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final barColor = colorScheme.primary;

    return Semantics(
      label: '${cefrTrackTitle(l10n, track.kind)}: '
          '${cefrTrackLevelLabel(l10n, track)}',
      hint: isLoading ? null : cefrTrackXpLabel(l10n, track),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                cefrTrackIcon(track.kind),
                size: compact ? 16 : 18,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  cefrTrackTitle(l10n, track.kind),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              _LevelBadge(
                label: isLoading ? '—' : cefrTrackLevelLabel(l10n, track),
                background: colorScheme.primaryContainer,
                foreground: colorScheme.onPrimaryContainer,
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              minHeight: 5,
              value: isLoading ? 0 : track.progress,
              backgroundColor: _trackBackground(colorScheme),
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isLoading ? ' ' : cefrTrackXpLabel(l10n, track),
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}

/// A track reduced to its bar, level, and XP, for the hubs.
class CefrProgressTrackCard extends StatelessWidget {
  const CefrProgressTrackCard({
    super.key,
    required this.track,
    this.isLoading = false,
    this.compact = false,
  });

  final CefrTrackProgress track;
  final bool isLoading;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '${cefrTrackTitle(l10n, track.kind)}: '
          '${cefrTrackLevelLabel(l10n, track)}',
      hint: isLoading ? null : cefrTrackXpLabel(l10n, track),
      child: CefrCardChrome(
        padding: EdgeInsets.fromLTRB(12, compact ? 8 : 10, 12, compact ? 8 : 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      value: isLoading ? 0 : track.progress,
                      backgroundColor: _trackBackground(colorScheme),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        colorScheme.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _LevelBadge(
                  label: isLoading ? '—' : cefrTrackLevelLabel(l10n, track),
                  background: colorScheme.primaryContainer,
                  foreground: colorScheme.onPrimaryContainer,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              isLoading ? ' ' : cefrTrackXpLabel(l10n, track),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _trackBackground(ColorScheme colorScheme) {
  return colorScheme.brightness == Brightness.dark
      ? colorScheme.onSurface.withValues(alpha: 0.24)
      : colorScheme.outline.withValues(alpha: 0.16);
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
    );
  }
}

class _LevelBadge extends StatelessWidget {
  const _LevelBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
