import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_widgets.dart';

/// One row for the vocab packs of a level ("A1 · 3 of 5 packs on"): a tap turns them all
/// on or off, a long press keeps only them, the chevron shows the single packs.
class FilterSheetPackLevelRow extends StatelessWidget {
  const FilterSheetPackLevelRow({
    super.key,
    required this.level,
    required this.packCount,
    required this.selectedCount,
    required this.count,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onTap,
    required this.onLongPress,
  });

  final String level;
  final int packCount;
  final int selectedCount;
  final int? count;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return FilterSheetTopicRow(
      icon: '📚',
      title: level,
      count: count,
      description: l10n.filterPackLevelPacksOn(selectedCount, packCount),
      isSelected: selectedCount == packCount,
      trailingActions: FilterSheetCompactActionIcon(
        icon: expanded ? Icons.expand_less : Icons.expand_more,
        color: theme.colorScheme.onSurface.withValues(
          alpha: theme.brightness == Brightness.light ? 0.58 : 0.75,
        ),
        tooltip: l10n.filterPackLevelShowPacks,
        onTap: onToggleExpanded,
      ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
