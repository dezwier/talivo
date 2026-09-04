import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_articles_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Soft gold landscape behind the Course favorites / catalog card.
const String kCourseLibraryAsset = 'assets/images/talks/articles.jpg';

void openCourseFavoritesDrawer({
  required BuildContext context,
  required List<GrammarCatalogFeature> favorites,
  int? selectedFeatureId,
  required ValueChanged<GrammarCatalogFeature> onOpenFeature,
}) {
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

/// Compact gold card: Favorites (primary) and Full catalog (secondary).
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const tint = LearnHubActionButton.reviewTint;
    final accent = courseHubAccent(tint, enabled: true, scheme: scheme);
    final actionRadius = BorderRadius.circular(LearnHubTileChrome.radius);

    return CourseHubLandscapeCard(
      tint: tint,
      imageAsset: kCourseLibraryAsset,
      imageAlignment: const Alignment(0.25, 0.0),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              LearnHubIconWell(
                icon: Icons.star_rounded,
                accent: accent,
                size: 40,
                iconSize: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.grammarCatalogFavoritesSectionTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.courseFavoritesSavedCount(favorites.length),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.55),
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                        fontSize: AppTypography.scaleFontSize(12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: RepaintBoundary(
                  key: favoritesTutorialKey,
                  child: FilledButton.icon(
                    key: const ValueKey<String>('course-open-favorites'),
                    onPressed: () => openCourseFavoritesDrawer(
                      context: context,
                      favorites: favorites,
                      selectedFeatureId: selectedFeatureId,
                      onOpenFeature: onOpenFavorite,
                    ),
                    icon: const Icon(Icons.star_rounded, size: 18),
                    label: Text(
                      l10n.grammarCatalogFavoritesSectionTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: actionRadius,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: RepaintBoundary(
                  key: catalogTutorialKey,
                  child: FilledButton.icon(
                    key: const ValueKey<String>('course-open-catalog'),
                    onPressed: onOpenCatalog,
                    icon: const Icon(Icons.menu_book_rounded, size: 18),
                    label: Text(
                      l10n.courseFullCatalogTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.surface,
                      foregroundColor: accent,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: actionRadius,
                        side: BorderSide(
                          color: accent.withValues(alpha: 0.28),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
