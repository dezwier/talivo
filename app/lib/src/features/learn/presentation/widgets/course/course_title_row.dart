import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_catalog_versions_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_favorites_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_header_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseTitleRow extends StatelessWidget {
  const CourseTitleRow({
    super.key,
    required this.favorites,
    required this.selectedFeatureId,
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
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.route_rounded,
          size: 20,
          color: colorScheme.primary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            l10n.navCourse,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (catalogModels.length > 1) ...[
          CourseCatalogVersionsButton(
            models: catalogModels,
            selectedModel: catalogModel,
            onSelectModel: onSelectCatalogModel,
          ),
          const SizedBox(width: 8),
        ],
        CourseFavoritesButton(
          favorites: favorites,
          selectedFeatureId: selectedFeatureId,
          onOpenFeature: onOpenFavorite,
        ),
        const SizedBox(width: 8),
        CourseHeaderActionButton(
          icon: Icons.menu_book_outlined,
          label: l10n.courseOpenCatalog,
          onPressed: onOpenCatalog,
        ),
      ],
    );
  }
}
