import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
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
    required this.onOpenCatalog,
    required this.onOpenFavorite,
    this.catalogTutorialKey,
    this.favoritesTutorialKey,
  });

  final List<GrammarCatalogFeature> favorites;
  final int? selectedFeatureId;
  final VoidCallback onOpenCatalog;
  final ValueChanged<GrammarCatalogFeature> onOpenFavorite;
  final Key? catalogTutorialKey;
  final Key? favoritesTutorialKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: RepaintBoundary(
              key: catalogTutorialKey,
              child: CourseShortcutCard(
                key: const ValueKey<String>('course-open-catalog'),
                icon: Icons.menu_book_rounded,
                iconColor:
                    LearnHubTileChrome.accent(LearnHubActionButton.learnTint),
                title: l10n.courseFullCatalogTitle,
                subtitle: l10n.courseFullCatalogSubtitle,
                onPressed: onOpenCatalog,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: RepaintBoundary(
              key: favoritesTutorialKey,
              child: CourseFavoritesButton(
                favorites: favorites,
                selectedFeatureId: selectedFeatureId,
                onOpenFeature: onOpenFavorite,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
