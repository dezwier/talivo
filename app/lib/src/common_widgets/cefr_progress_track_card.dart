import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/cefr_colors.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/text_utils.dart';

/// Shown in the level badge while the user is still below A1.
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

String cefrTrackUnit(AppLocalizations l10n, CefrTrackKind kind) {
  switch (kind) {
    case CefrTrackKind.vocabulary:
      return l10n.cefrTrackVocabularyUnit;
    case CefrTrackKind.theory:
      return l10n.cefrTrackTheoryUnit;
    case CefrTrackKind.communication:
      return l10n.cefrTrackCommunicationUnit;
  }
}

/// The running count for a track: `1.200 / 2.000 words mastered to B1`, or
/// just the total once the top level is reached.
///
/// Kept out of the cards themselves — tapping the level badge reveals it.
String cefrTrackValueLabel(AppLocalizations l10n, CefrTrackProgress track) {
  final unit = cefrTrackUnit(l10n, track.kind);
  final value = formatCountWithDotSeparator(track.value);
  final nextLevel = track.nextLevel;
  final nextThreshold = track.nextThreshold;
  if (nextLevel == null || nextThreshold == null) {
    return l10n.cefrTrackComplete(value, unit);
  }
  return l10n.cefrTrackTowardNext(
    value,
    formatCountWithDotSeparator(nextThreshold),
    unit,
    nextLevel,
  );
}

/// One CEFR track: screen icon, name, colour-coded level, and a progress bar.
///
/// Chrome-free so the profile can stack all three inside a single card; the
/// hubs wrap a barer version in [CefrProgressTrackCard].
class CefrProgressTrackContent extends StatelessWidget {
  const CefrProgressTrackContent({
    super.key,
    required this.track,
    this.isLoading = false,
    this.compact = false,
  });

  final CefrTrackProgress track;

  /// Renders the chrome with an empty bar while the first load runs.
  final bool isLoading;

  /// Tighter padding and type for the hub headers.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final level = track.level;
    final colors = _CefrTrackColors.of(level, colorScheme);
    final badgeBg = colors.badgeBackground;
    final badgeFg = colors.badgeForeground;
    final barColor = colors.bar;

    return Semantics(
      label: '${cefrTrackTitle(l10n, track.kind)}: '
          '${level ?? l10n.cefrTrackNoLevel}',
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
                label: level ?? kCefrNoLevelLabel,
                background: badgeBg,
                foreground: badgeFg,
                tooltip: isLoading ? null : cefrTrackValueLabel(l10n, track),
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
        ],
      ),
    );
  }
}

/// A track reduced to its bar and level, for the hubs.
///
/// The screen it sits on already says which track this is, so the title and
/// the running count are left to the profile.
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
    final colorScheme = Theme.of(context).colorScheme;
    final level = track.level;
    final colors = _CefrTrackColors.of(level, colorScheme);

    // One node: with the title pruned away, the badge alone would read as a
    // bare level.
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '${cefrTrackTitle(l10n, track.kind)}: '
          '${level ?? l10n.cefrTrackNoLevel}',
      hint: isLoading ? null : cefrTrackValueLabel(l10n, track),
      child: CefrCardChrome(
        padding: EdgeInsets.fromLTRB(12, compact ? 8 : 10, 12, compact ? 8 : 10),
        child: Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  value: isLoading ? 0 : track.progress,
                  backgroundColor: _trackBackground(colorScheme),
                  valueColor: AlwaysStoppedAnimation<Color>(colors.bar),
                ),
              ),
            ),
            const SizedBox(width: 10),
            _LevelBadge(
              label: level ?? kCefrNoLevelLabel,
              background: colors.badgeBackground,
              foreground: colors.badgeForeground,
              tooltip: isLoading ? null : cefrTrackValueLabel(l10n, track),
            ),
          ],
        ),
      ),
    );
  }
}

/// Unfilled part of the bar. `outline` is already dim on the dark surface, so
/// dark mode tints towards `onSurface` to keep the empty track readable.
Color _trackBackground(ColorScheme colorScheme) {
  return colorScheme.brightness == Brightness.dark
      ? colorScheme.onSurface.withValues(alpha: 0.24)
      : colorScheme.outline.withValues(alpha: 0.16);
}

/// Badge and bar colours for a level; grey while still below A1.
class _CefrTrackColors {
  const _CefrTrackColors({
    required this.badgeBackground,
    required this.badgeForeground,
    required this.bar,
  });

  final Color badgeBackground;
  final Color badgeForeground;
  final Color bar;

  factory _CefrTrackColors.of(String? level, ColorScheme colorScheme) {
    if (level == null) {
      return _CefrTrackColors(
        badgeBackground: colorScheme.surfaceContainerHighest,
        badgeForeground: colorScheme.onSurface.withValues(alpha: 0.6),
        bar: colorScheme.primary.withValues(alpha: 0.7),
      );
    }
    final background = cefrPastelBg(level, colorScheme);
    return _CefrTrackColors(
      badgeBackground: background,
      badgeForeground: onCefrPastelBg(background, colorScheme),
      bar: background,
    );
  }
}

/// Surface, 12 radius, hairline outline, light shadow — the card look the
/// profile and the hubs share.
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

/// The level, and — on tap — the count behind it.
class _LevelBadge extends StatelessWidget {
  const _LevelBadge({
    required this.label,
    required this.background,
    required this.foreground,
    this.tooltip,
  });

  final String label;
  final Color background;
  final Color foreground;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badge = Container(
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
    final message = tooltip;
    if (message == null) return badge;

    final colorScheme = theme.colorScheme;
    return Tooltip(
      message: message,
      // Tooltip keeps itself inside the overlay, so the count stays fully
      // visible wherever the badge sits.
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 3),
      preferBelow: false,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.inverseSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: theme.textTheme.bodySmall?.copyWith(
        color: colorScheme.onInverseSurface,
      ),
      child: badge,
    );
  }
}
