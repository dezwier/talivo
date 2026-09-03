import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/cefr_colors.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/text_utils.dart';

/// Shown in the level badge while the user is still below A1.
const String kCefrNoLevelLabel = '–';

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

/// One CEFR track: screen icon, name, colour-coded level, count vs the next
/// level, and a progress bar.
///
/// The profile stacks all three; each hub shows only its own.
class CefrProgressTrackCard extends StatelessWidget {
  const CefrProgressTrackCard({
    super.key,
    required this.track,
    this.isLoading = false,
    this.compact = false,
  });

  final CefrTrackProgress track;

  /// Renders the chrome with placeholder text while the first load runs.
  final bool isLoading;

  /// Tighter padding and type for the hub headers.
  final bool compact;

  String _valueLabel(AppLocalizations l10n) {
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final level = track.level;
    final badgeBg = level == null
        ? colorScheme.surfaceContainerHighest
        : cefrPastelBg(level, colorScheme);
    final badgeFg = level == null
        ? colorScheme.onSurface.withValues(alpha: 0.6)
        : onCefrPastelBg(badgeBg, colorScheme);
    final barColor = level == null
        ? colorScheme.primary.withValues(alpha: 0.7)
        : badgeBg;

    return Semantics(
      label: '${cefrTrackTitle(l10n, track.kind)}: '
          '${level ?? l10n.cefrTrackNoLevel}',
      child: Container(
        decoration: BoxDecoration(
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
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, compact ? 8 : 10, 12, compact ? 8 : 10),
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
                  ),
                ],
              ),
              SizedBox(height: compact ? 4 : 6),
              Text(
                isLoading ? '' : _valueLabel(l10n),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.7),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              SizedBox(height: compact ? 4 : 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  minHeight: 5,
                  value: isLoading ? 0 : track.progress,
                  backgroundColor: colorScheme.outline.withValues(alpha: 0.16),
                  valueColor: AlwaysStoppedAnimation<Color>(barColor),
                ),
              ),
            ],
          ),
        ),
      ),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
