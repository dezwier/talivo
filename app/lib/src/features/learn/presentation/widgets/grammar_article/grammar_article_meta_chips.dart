import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

/// Category + CEFR chips for grammar article chrome (sheet + nested route).
class GrammarArticleMetaChips extends StatelessWidget {
  const GrammarArticleMetaChips({
    super.key,
    required this.theme,
    this.feature,
    this.compact = false,
    this.isRead = false,
  });

  final ThemeData theme;
  final GrammarCatalogFeature? feature;
  final bool compact;
  final bool isRead;

  @override
  Widget build(BuildContext context) {
    final categoryLabel = feature != null
        ? grammarCatalogCategoryFromFeatureName(feature!.name)
        : null;

    final cs = theme.colorScheme;
    final cefrBg = feature != null
        ? grammarCatalogCefrPastelBg(feature!.cefr, cs)
        : cs.surfaceContainerHighest;
    final cefrOnBg = grammarCatalogOnPastelBg(cefrBg, cs);
    final categoryBg = categoryLabel != null
        ? grammarCatalogCategoryPastelBg(categoryLabel, cs)
        : cs.surfaceContainerHighest;
    final categoryOnBg = grammarCatalogOnPastelBg(categoryBg, cs);

    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w800,
    );
    final cefrLabelStyle = theme.textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w900,
    );

    final wrap = Wrap(
      spacing: compact ? 6 : 8,
      runSpacing: compact ? 4 : 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (categoryLabel != null)
          Chip(
            visualDensity:
                compact ? VisualDensity.compact : VisualDensity.standard,
            materialTapTargetSize: compact
                ? MaterialTapTargetSize.shrinkWrap
                : MaterialTapTargetSize.padded,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 4 : 4,
              vertical: compact ? 0 : 0,
            ),
            backgroundColor: categoryBg,
            avatar: Icon(
              grammarCatalogCategoryIcon(categoryLabel),
              size: compact ? 16 : 18,
            ),
            label: Text(
              categoryLabel,
              style: labelStyle?.copyWith(
                color: categoryOnBg,
                fontSize: compact ? 11.5 : null,
                height: compact ? 1.1 : null,
              ),
            ),
            side: BorderSide.none,
          ),
        if (feature != null)
          Chip(
            visualDensity:
                compact ? VisualDensity.compact : VisualDensity.standard,
            materialTapTargetSize: compact
                ? MaterialTapTargetSize.shrinkWrap
                : MaterialTapTargetSize.padded,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 5 : 6,
              vertical: compact ? 0 : 0,
            ),
            backgroundColor: cefrBg,
            label: Text(
              feature!.cefr,
              style: cefrLabelStyle?.copyWith(
                color: cefrOnBg,
                fontSize: compact ? 11.5 : null,
                height: compact ? 1.1 : null,
              ),
            ),
            side: BorderSide.none,
          ),
      ],
    );
    if (isRead) {
      return Opacity(opacity: 0.45, child: wrap);
    }
    return wrap;
  }
}
