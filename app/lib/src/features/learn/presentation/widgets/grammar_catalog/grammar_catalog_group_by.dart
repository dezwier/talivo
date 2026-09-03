import 'package:flutter/material.dart';

enum GrammarCatalogGroupBy {
  category,
  cefr,
}

/// Category / CEFR switch used in the catalog AppBar.
class GrammarCatalogGroupByToggle extends StatelessWidget {
  const GrammarCatalogGroupByToggle({
    super.key,
    required this.groupBy,
    required this.onChanged,
  });

  final GrammarCatalogGroupBy groupBy;
  final ValueChanged<GrammarCatalogGroupBy> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isCefr = groupBy == GrammarCatalogGroupBy.cefr;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Category',
          style: theme.textTheme.labelMedium?.copyWith(
            color: isCefr
                ? colorScheme.onSurface.withValues(alpha: 0.55)
                : colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        Switch(
          value: isCefr,
          activeThumbColor: colorScheme.onSurface,
          activeTrackColor: colorScheme.outline.withValues(alpha: 0.35),
          inactiveThumbColor: colorScheme.onSurface.withValues(alpha: 0.75),
          inactiveTrackColor: colorScheme.outline.withValues(alpha: 0.2),
          trackOutlineColor:
              const WidgetStatePropertyAll<Color>(Colors.transparent),
          onChanged: (value) {
            final next = value
                ? GrammarCatalogGroupBy.cefr
                : GrammarCatalogGroupBy.category;
            if (next == groupBy) return;
            onChanged(next);
          },
        ),
        Text(
          'CEFR',
          style: theme.textTheme.labelMedium?.copyWith(
            color: isCefr
                ? colorScheme.onSurface
                : colorScheme.onSurface.withValues(alpha: 0.55),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
