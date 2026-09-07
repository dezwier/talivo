import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/l10n/generated/app_localizations.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_feature_row.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

class GrammarCatalogResumeSection extends StatelessWidget {
  const GrammarCatalogResumeSection({
    super.key,
    required this.feature,
    required this.allFeatures,
    required this.theme,
    required this.colorScheme,
    required this.groupBy,
    required this.selectedFeatureId,
    required this.onOpenFeature,
  });

  final GrammarCatalogFeature feature;
  final List<GrammarCatalogFeature> allFeatures;
  final ThemeData theme;
  final ColorScheme colorScheme;
  final GrammarCatalogGroupBy groupBy;
  final int? selectedFeatureId;
  final void Function(GrammarCatalogFeature feature) onOpenFeature;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final noReads = !allFeatures.any((f) => f.articleRead);
    final titleText = (noReads && feature.step == 1)
        ? l10n.grammarCatalogStartLearningSectionTitle
        : l10n.grammarCatalogResumeLearningSectionTitle;
    final titleRow = Text(
      titleText,
      style: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    const resumeCardRadius = 12.0;
    final outlineSoft = colorScheme.outline.withValues(alpha: 0.2);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(resumeCardRadius),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(resumeCardRadius),
            side: BorderSide(color: outlineSoft, width: 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: titleRow,
                ),
              ),
              GrammarCatalogFeatureRow(
                onTap: () => onOpenFeature(feature),
                isSelected: selectedFeatureId == feature.id,
                categoryLabel: grammarCatalogCategoryFromFeatureName(
                  feature.name,
                ),
                cefr: feature.cefr,
                showCategoryIcon: groupBy == GrammarCatalogGroupBy.category,
                step: feature.step,
                title: feature.displayTitle,
                description: feature.articleDescription,
                isRead: feature.articleRead,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
