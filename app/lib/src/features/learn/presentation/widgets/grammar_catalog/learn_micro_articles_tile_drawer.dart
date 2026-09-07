import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_feature_row.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_grouping.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_tile_data.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class LearnMicroArticlesTileDrawer extends StatelessWidget {
  const LearnMicroArticlesTileDrawer({
    super.key,
    required this.tile,
    required this.isOnline,
    required this.scrollController,
    required this.onOpenFeature,
    this.lockUpcoming = false,
    this.progressFeatures,
  });

  final LearnMicroArticlesTileData tile;
  final bool isOnline;
  final ScrollController? scrollController;
  final Future<void> Function(GrammarCatalogFeature feature) onOpenFeature;
  final bool lockUpcoming;
  final List<GrammarCatalogFeature>? progressFeatures;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: theme.brightness == Brightness.dark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.onSurface.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tile.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tile.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: colorScheme.outline.withValues(alpha: 0.2),
              ),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: EdgeInsets.only(
                    top: 2,
                    bottom: MediaQuery.of(context).padding.bottom + 12,
                  ),
                  itemCount: tile.features.length,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: colorScheme.outline.withValues(alpha: 0.2),
                  ),
                  itemBuilder: (ctx, i) {
                    final feature = tile.features[i];
                    final locked = lockUpcoming &&
                        grammarCatalogFeatureIsUpcomingLocked(
                          feature,
                          progressFeatures: progressFeatures ?? tile.features,
                        );
                    return IgnorePointer(
                      ignoring: !isOnline,
                      child: Opacity(
                        opacity: isOnline ? 1 : 0.6,
                        child: Builder(
                          builder: (rowContext) {
                            final l10n = AppLocalizations.of(rowContext)!;
                            return GrammarCatalogFeatureRow(
                              onTap: () {
                                if (locked) {
                                  AppSnackbar.showNeutralAt(
                                    rowContext,
                                    message: l10n.courseLocked,
                                  );
                                  return;
                                }
                                onOpenFeature(feature);
                              },
                              isSelected: false,
                              categoryLabel:
                                  grammarCatalogCategoryFromFeatureName(
                                feature.name,
                              ),
                              cefr: feature.cefr,
                              showCategoryIcon: tile.showCategoryIconOnRows,
                              step: feature.step,
                              title: feature.displayTitle,
                              description: feature.articleDescription,
                              isRead: feature.articleRead,
                              dimWhenRead: false,
                              showReadCheck: true,
                              isLocked: locked,
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
