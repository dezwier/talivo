import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// A filter sheet's header count: [filtered] words from [total]. In a language
/// written in several scripts each word is a card per script, each with its own
/// Leitner bin: [scriptCards] cards in [scripts] scripts (null where not).
typedef FilterSheetCount = ({
  int filtered,
  int total,
  int? scriptCards,
  int scripts,
});

/// Single reusable "filtered from total" line for filter sheets (Cards + Learn),
/// with "200 cards in 2 scripts" under it when the words are cards per script.
class FilterSheetHeaderCount extends StatelessWidget {
  const FilterSheetHeaderCount({
    super.key,
    required this.filtered,
    required this.total,
    this.scriptCards,
    this.scripts = 1,
  });

  final int? filtered;
  final int? total;
  final int? scriptCards;
  final int scripts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtleStyle = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.48),
      fontWeight: FontWeight.w500,
      letterSpacing: 0.2,
    );

    if (filtered == null || total == null) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context)!;
    final pair = Text(
      l10n.filterSheetCountPair(filtered!, total!),
      style: subtleStyle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final cards = scriptCards;
    if (cards == null || scripts < 2 || cards == filtered) return pair;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        pair,
        Text(
          l10n.filterSheetScriptCards(cards, scripts),
          style: subtleStyle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
