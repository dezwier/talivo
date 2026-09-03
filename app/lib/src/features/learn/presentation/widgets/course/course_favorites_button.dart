import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_articles_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_goose_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_shortcut_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseFavoritesButton extends StatelessWidget {
  const CourseFavoritesButton({
    super.key,
    required this.favorites,
    this.selectedFeatureId,
    required this.onOpenFeature,
  });

  final List<GrammarCatalogFeature> favorites;
  final int? selectedFeatureId;
  final ValueChanged<GrammarCatalogFeature> onOpenFeature;

  void _openDrawer(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    showCourseArticlesDrawer(
      context: context,
      title: l10n.grammarCatalogFavoritesSectionTitle,
      features: favorites,
      selectedFeatureId: selectedFeatureId,
      lockUpcoming: false,
      emptyMessage: l10n.grammarCatalogFavoritesSectionSubtitle,
      initialChildSize: 0.9,
      snapSizes: null,
      onSelect: onOpenFeature,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return CourseShortcutCard(
      icon: Icons.star_rounded,
      iconColor: kCourseGooseStarGold,
      title: l10n.grammarCatalogFavoritesSectionTitle,
      subtitle: l10n.courseFavoritesSavedCount(favorites.length),
      onPressed: () => _openDrawer(context),
    );
  }
}
