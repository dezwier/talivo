import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_catalog_versions_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_favorites_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_shortcut_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseShortcutCards extends StatelessWidget {
  const CourseShortcutCards({
    super.key,
    required this.favorites,
    this.selectedFeatureId,
    required this.catalogModels,
    required this.catalogModel,
    required this.onOpenCatalog,
    required this.onOpenFavorite,
    required this.onSelectCatalogModel,
  });

  final List<GrammarCatalogFeature> favorites;
  final int? selectedFeatureId;
  final List<String> catalogModels;
  final String? catalogModel;
  final VoidCallback onOpenCatalog;
  final ValueChanged<GrammarCatalogFeature> onOpenFavorite;
  final ValueChanged<String> onSelectCatalogModel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: CourseShortcutCard(
              key: const ValueKey<String>('course-open-catalog'),
              icon: Icons.menu_book_rounded,
              iconColor:
                  LearnHubTileChrome.accent(LearnHubActionButton.learnTint),
              title: l10n.courseFullCatalogTitle,
              subtitle: l10n.courseFullCatalogSubtitle,
              onPressed: onOpenCatalog,
              trailing: catalogModels.length > 1
                  ? CourseCatalogVersionsButton(
                      models: catalogModels,
                      selectedModel: catalogModel,
                      onSelectModel: onSelectCatalogModel,
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: CourseFavoritesButton(
              favorites: favorites,
              selectedFeatureId: selectedFeatureId,
              onOpenFeature: onOpenFavorite,
            ),
          ),
        ],
      ),
    );
  }
}
