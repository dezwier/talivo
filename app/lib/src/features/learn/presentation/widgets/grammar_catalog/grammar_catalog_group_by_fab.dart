import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';

class GrammarCatalogGroupByFab extends StatelessWidget {
  const GrammarCatalogGroupByFab({
    super.key,
    required this.groupBy,
    required this.onSetGroupBy,
    required this.colorScheme,
  });

  final GrammarCatalogGroupBy groupBy;
  final ValueChanged<GrammarCatalogGroupBy> onSetGroupBy;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    final isCefr = groupBy == GrammarCatalogGroupBy.cefr;
    final icon = isCefr ? Icons.category_rounded : Icons.trending_up_rounded;
    final tooltip = isCefr ? 'Switch to Category View' : 'Switch to CEFR View';
    return FloatingActionButton.small(
      heroTag: 'grammar_catalog_group_by_fab',
      backgroundColor: colorScheme.surfaceContainerHighest,
      foregroundColor: colorScheme.onSurface,
      onPressed: () {
        onSetGroupBy(
          isCefr
              ? GrammarCatalogGroupBy.category
              : GrammarCatalogGroupBy.cefr,
        );
      },
      tooltip: tooltip,
      child: Icon(icon),
    );
  }
}
