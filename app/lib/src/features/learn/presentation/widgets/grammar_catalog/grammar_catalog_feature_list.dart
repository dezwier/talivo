import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_favorites_section.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_grouping.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_resume_section.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_loading_placeholder.dart';

class GrammarCatalogFeatureList extends StatelessWidget {
  const GrammarCatalogFeatureList({
    super.key,
    required this.featuresError,
    required this.isLoadingFeatures,
    required this.features,
    required this.groups,
    required this.scrollController,
    required this.resumeFeature,
    required this.favs,
    required this.groupBy,
    required this.expandedGroupKeys,
    required this.onGroupExpansionChanged,
    required this.selectedFeatureId,
    required this.onOpenFeature,
    required this.theme,
    required this.colorScheme,
  });

  final String? featuresError;
  final bool isLoadingFeatures;
  final List<GrammarCatalogFeature> features;
  final List<GrammarCatalogFeatureGroup> groups;
  final ScrollController? scrollController;
  final GrammarCatalogFeature? resumeFeature;
  final List<GrammarCatalogFeature> favs;
  final GrammarCatalogGroupBy groupBy;
  final Set<String> expandedGroupKeys;
  final void Function(String groupKey, bool expanded) onGroupExpansionChanged;
  final int? selectedFeatureId;
  final void Function(GrammarCatalogFeature feature) onOpenFeature;
  final ThemeData theme;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    if (featuresError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Failed to load language features catalog.\n$featuresError',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (isLoadingFeatures && features.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: LearnMicroArticlesLoadingPlaceholder(),
      );
    }

    if (features.isEmpty) {
      return const Center(child: Text('No language features found.'));
    }

    final groupWidgets = <Widget>[
      for (final g in groups)
        GrammarCatalogGroupCard(
          group: g,
          theme: theme,
          colorScheme: colorScheme,
          groupBy: groupBy,
          expandedGroupKeys: expandedGroupKeys,
          onExpandedChanged: onGroupExpansionChanged,
          selectedFeatureId: selectedFeatureId,
          onOpenFeature: onOpenFeature,
        ),
    ];

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 78),
      children: [
        if (resumeFeature != null)
          GrammarCatalogResumeSection(
            feature: resumeFeature!,
            allFeatures: features,
            theme: theme,
            colorScheme: colorScheme,
            groupBy: groupBy,
            selectedFeatureId: selectedFeatureId,
            onOpenFeature: onOpenFeature,
          ),
        GrammarCatalogFavoritesSection(
          favs: favs,
          theme: theme,
          colorScheme: colorScheme,
          groupBy: groupBy,
          expandedGroupKeys: expandedGroupKeys,
          onExpandedChanged: onGroupExpansionChanged,
          selectedFeatureId: selectedFeatureId,
          onOpenFeature: onOpenFeature,
        ),
        if (groups.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 6),
            child: Center(
              child: SizedBox(
                width: 52,
                height: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.outline.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(0.5),
                  ),
                ),
              ),
            ),
          ),
        ],
        ...groupWidgets,
      ],
    );
  }
}
