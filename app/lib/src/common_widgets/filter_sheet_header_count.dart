import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Single reusable "filtered from total" line for filter sheets (Cards + Learn).
class FilterSheetHeaderCount extends StatelessWidget {
  const FilterSheetHeaderCount({
    super.key,
    required this.filtered,
    required this.total,
  });

  final int? filtered;
  final int? total;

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
    return Text(
      l10n.filterSheetCountPair(filtered!, total!),
      style: subtleStyle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
