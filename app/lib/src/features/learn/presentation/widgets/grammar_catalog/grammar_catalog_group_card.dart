import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/l10n/generated/app_localizations.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_expansion_tile.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_feature_row.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_grouping.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

class GrammarCatalogGroupCard extends StatelessWidget {
  const GrammarCatalogGroupCard({
    super.key,
    required this.group,
    required this.theme,
    required this.colorScheme,
    required this.groupBy,
    required this.expandedGroupKeys,
    required this.onExpandedChanged,
    required this.selectedFeatureId,
    required this.onOpenFeature,
  });

  final GrammarCatalogFeatureGroup group;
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
    final groupIsCategory = groupBy == GrammarCatalogGroupBy.category;

    final groupHeaderBg = groupIsCategory
        ? grammarCatalogCategoryPastelBg(group.key, colorScheme)
        : grammarCatalogCefrPastelBg(group.key, colorScheme);

    final groupHeaderOnBg =
        grammarCatalogOnPastelBg(groupHeaderBg, colorScheme);

    final groupHeaderLabel =
        groupIsCategory ? group.key : '${group.key} Level CEFR';
    final groupHeaderDescription = groupIsCategory
        ? grammarCatalogCategoryShortExplanation(group.key)
        : grammarCatalogCefrShortExplanation(group.key);
    final readCountInGroup = group.items.where((f) => f.articleRead).length;
    final readProgress = group.items.isEmpty
        ? 0.0
        : (readCountInGroup / group.items.length).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        clipBehavior: Clip.antiAlias,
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GrammarCatalogGroupExpansionTile(
              theme: theme,
              groupKey: group.key,
              isExpanded: expandedGroupKeys.contains(group.key),
              onExpandedChanged: (v) => onExpandedChanged(group.key, v),
              title: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: groupHeaderBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      groupIsCategory
                          ? grammarCatalogCategoryIcon(group.key)
                          : grammarCatalogCefrIcon(group.key),
                      size: 20,
                      color: groupHeaderOnBg,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                groupHeaderLabel,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              l10n.grammarCatalogGroupReadProgress(
                                readCountInGroup,
                                group.items.length,
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12,
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.55),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          groupHeaderDescription,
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
                for (int i = 0; i < group.items.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      thickness: 1,
                      indent: 16,
                      endIndent: 16,
                    ),
                  GrammarCatalogFeatureRow(
                    onTap: () => onOpenFeature(group.items[i]),
                    isSelected: selectedFeatureId == group.items[i].id,
                    categoryLabel: grammarCatalogCategoryFromFeatureName(
                      group.items[i].name,
                    ),
                    cefr: group.items[i].cefr,
                    showCategoryIcon: groupBy == GrammarCatalogGroupBy.cefr,
                    step: group.items[i].step,
                    title: group.items[i].displayTitle,
                    description: group.items[i].articleDescription,
                    isRead: group.items[i].articleRead,
                  ),
                ],
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: LinearProgressIndicator(
                minHeight: 4,
                value: readProgress,
                backgroundColor: colorScheme.outline.withValues(alpha: 0.16),
                valueColor: AlwaysStoppedAnimation<Color>(
                  groupHeaderBg.withValues(alpha: 0.95),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
