import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_expansion_tile.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_feature_row.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_grouping.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

class GrammarCatalogFavoritesSection extends StatelessWidget {
  const GrammarCatalogFavoritesSection({
    super.key,
    required this.favs,
    required this.theme,
    required this.colorScheme,
    required this.groupBy,
    required this.expandedGroupKeys,
    required this.onExpandedChanged,
    required this.selectedFeatureId,
    required this.onOpenFeature,
  });

  final List<GrammarCatalogFeature> favs;
  final ThemeData theme;
  final ColorScheme colorScheme;
  final GrammarCatalogGroupBy groupBy;
  final Set<String> expandedGroupKeys;
  final void Function(String groupKey, bool expanded) onExpandedChanged;
  final int? selectedFeatureId;
  final void Function(GrammarCatalogFeature feature) onOpenFeature;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final c2Pastel = grammarCatalogCefrPastelBg('C2', colorScheme);
    const c2GoldIcon = Color(0xFFFFCA28);

    final favoritesTitleRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            l10n.grammarCatalogFavoritesSectionTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '${favs.length}',
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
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
        child: GrammarCatalogGroupExpansionTile(
          theme: theme,
          groupKey: kGrammarCatalogFavoritesGroupKey,
          isExpanded:
              expandedGroupKeys.contains(kGrammarCatalogFavoritesGroupKey),
          onExpandedChanged: (v) =>
              onExpandedChanged(kGrammarCatalogFavoritesGroupKey, v),
          title: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: c2Pastel.withValues(alpha: 0.42),
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.all(8),
                child: const Icon(
                  Icons.star_rounded,
                  size: 20,
                  color: c2GoldIcon,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    favoritesTitleRow,
                    const SizedBox(height: 2),
                    Text(
                      l10n.grammarCatalogFavoritesSectionSubtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          children: [
            if (favs.isNotEmpty)
              for (int i = 0; i < favs.length; i++) ...[
                if (i > 0)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    indent: 16,
                    endIndent: 16,
                  ),
                GrammarCatalogFeatureRow(
                  onTap: () => onOpenFeature(favs[i]),
                  isSelected: selectedFeatureId == favs[i].id,
                  categoryLabel: grammarCatalogCategoryFromFeatureName(
                    favs[i].name,
                  ),
                  cefr: favs[i].cefr,
                  showCategoryIcon: groupBy == GrammarCatalogGroupBy.category,
                  step: favs[i].step,
                  title: favs[i].articleTitle,
                  description: favs[i].articleDescription,
                  isRead: favs[i].articleRead,
                  dimWhenRead: false,
                ),
              ],
          ],
        ),
      ),
    );
  }
}
